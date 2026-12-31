import Foundation

/// What one Claude Code session has used so far: tokens by kind and what
/// they'd cost at Anthropic's API list prices. Claude Code writes every API
/// response's `usage` into the session transcript (and each subagent's into
/// its own, under `<session>/subagents/`), so that's where it's read from.
struct SessionUsage: Equatable {
    var input = 0
    var output = 0
    var cacheWrite5m = 0
    var cacheWrite1h = 0
    var cacheRead = 0
    /// US dollars.
    var cost: Double = 0
    /// Models that answered, as the transcript names them.
    var models: Set<String> = []
    /// Models priced by family because they're not in `ModelPricing`.
    var guessedModels: Set<String> = []
    /// Subagent transcripts counted in.
    var subagents = 0

    var cacheWrite: Int { cacheWrite5m + cacheWrite1h }
    var totalTokens: Int { input + output + cacheWrite + cacheRead }

    static func + (a: SessionUsage, b: SessionUsage) -> SessionUsage {
        var sum = a
        sum.input += b.input
        sum.output += b.output
        sum.cacheWrite5m += b.cacheWrite5m
        sum.cacheWrite1h += b.cacheWrite1h
        sum.cacheRead += b.cacheRead
        sum.cost += b.cost
        sum.models.formUnion(b.models)
        sum.guessedModels.formUnion(b.guessedModels)
        sum.subagents += b.subagents
        return sum
    }
}

/// One API response's usage, from a transcript line.
struct MessageUsage: Equatable {
    var model: String
    var input = 0
    var output = 0
    var cacheWrite5m = 0
    var cacheWrite1h = 0
    var cacheRead = 0
    /// Fast mode (`usage.speed == "fast"`), billed at a premium.
    var fast = false

    /// The usage on an `assistant` transcript line, keyed by its message id.
    /// Streaming writes one line per content block, all with the same id and
    /// usage, so callers keep one per id. nil for any other line.
    static func parse(line: Data) -> (id: String, usage: MessageUsage)? {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["type"] as? String == "assistant",
              let message = object["message"] as? [String: Any],
              let id = message["id"] as? String,
              let model = message["model"] as? String, model != "<synthetic>",
              let usage = message["usage"] as? [String: Any] else { return nil }
        func int(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? 0 }
        var result = MessageUsage(model: model)
        result.input = int(usage["input_tokens"])
        result.output = int(usage["output_tokens"])
        result.cacheRead = int(usage["cache_read_input_tokens"])
        let written = int(usage["cache_creation_input_tokens"])
        if let byTTL = usage["cache_creation"] as? [String: Any] {
            result.cacheWrite1h = int(byTTL["ephemeral_1h_input_tokens"])
            result.cacheWrite5m = max(written - result.cacheWrite1h, int(byTTL["ephemeral_5m_input_tokens"]))
        } else {
            result.cacheWrite5m = written
        }
        result.fast = usage["speed"] as? String == "fast"
        return (id, result)
    }
}

/// Anthropic API list prices, per million tokens (as of December 2026).
/// Cache writes cost 1.25× the input price for the 5-minute TTL and 2× for
/// the 1-hour one; cache reads have their own price per model. Claude on
/// Vertex AI and Amazon Bedrock is billed by Google and Amazon at their own
/// rates, so for those sessions this is an estimate.
enum ModelPricing {
    struct Price: Equatable {
        var input: Double
        var output: Double
        var cacheRead: Double
    }

    static let table: [String: Price] = [
        "claude-fable-5-2": Price(input: 8, output: 40, cacheRead: 0.20),
        "claude-mythos-5-2": Price(input: 8, output: 40, cacheRead: 0.20),
        "claude-fable-5-1": Price(input: 10, output: 50, cacheRead: 0.25),
        "claude-mythos-5-1": Price(input: 10, output: 50, cacheRead: 0.25),
        "claude-fable-5": Price(input: 10, output: 50, cacheRead: 1),
        "claude-mythos-5": Price(input: 10, output: 50, cacheRead: 1),
        "claude-opus-5-6": Price(input: 4, output: 20, cacheRead: 0.20),
        "claude-opus-5-5": Price(input: 4, output: 20, cacheRead: 0.20),
        "claude-opus-5": Price(input: 5, output: 25, cacheRead: 0.50),
        "claude-opus-4-8": Price(input: 5, output: 25, cacheRead: 0.50),
        "claude-opus-4-7": Price(input: 5, output: 25, cacheRead: 0.50),
        "claude-opus-4-6": Price(input: 5, output: 25, cacheRead: 0.50),
        "claude-sonnet-5-6": Price(input: 2, output: 10, cacheRead: 0.10),
        "claude-sonnet-5-5": Price(input: 2, output: 10, cacheRead: 0.10),
        "claude-sonnet-5": Price(input: 2, output: 10, cacheRead: 0.20),
        "claude-sonnet-4-6": Price(input: 3, output: 15, cacheRead: 0.30),
        "claude-haiku-5-5": Price(input: 0.10, output: 0.50, cacheRead: 0.01),
        "claude-haiku-4-5": Price(input: 1, output: 5, cacheRead: 0.10),
    ]

    /// Claude Haiku 5.5 costs five times as much for prompts over 100K tokens.
    static let haikuLongPrompt = 100_000
    static let haikuLongPrice = Price(input: 0.50, output: 2.50, cacheRead: 0.05)

    /// Models not in the table, by family: the most expensive recent price,
    /// so the estimate errs high.
    static let familyFallback: [(family: String, price: Price)] = [
        ("fable", Price(input: 10, output: 50, cacheRead: 1)),
        ("mythos", Price(input: 10, output: 50, cacheRead: 1)),
        ("opus", Price(input: 5, output: 25, cacheRead: 0.50)),
        ("sonnet", Price(input: 3, output: 15, cacheRead: 0.30)),
        ("haiku", Price(input: 1, output: 5, cacheRead: 0.10)),
    ]

    /// The model id without a platform prefix (`us.anthropic.`), a context
    /// suffix (`[1m]`) or a snapshot date (`@20251101`, `-20251101`).
    static func normalize(_ model: String) -> String {
        var id = model.lowercased()
        if let range = id.range(of: "claude-") { id = String(id[range.lowerBound...]) }
        if let bracket = id.firstIndex(of: "[") { id = String(id[..<bracket]) }
        if let at = id.firstIndex(of: "@") { id = String(id[..<at]) }
        if let date = id.range(of: #"-\d{8}$"#, options: .regularExpression) { id.removeSubrange(date) }
        return id
    }

    /// The price for `model` and whether it's exact (false: by family).
    static func price(for model: String) -> (price: Price, exact: Bool)? {
        let id = normalize(model)
        if let key = table.keys.filter({ id == $0 || id.hasPrefix($0 + "-") }).max(by: { $0.count < $1.count }),
           let price = table[key] {
            return (price, true)
        }
        return familyFallback.first { id.contains($0.family) }.map { ($0.price, false) }
    }

    /// Dollars for one response.
    static func cost(_ usage: MessageUsage) -> Double {
        guard var price = price(for: usage.model)?.price else { return 0 }
        if normalize(usage.model).hasPrefix("claude-haiku-5-5"),
           usage.input + usage.cacheWrite5m + usage.cacheWrite1h + usage.cacheRead > haikuLongPrompt {
            price = haikuLongPrice
        }
        let perToken = 1.0 / 1_000_000
        var dollars = Double(usage.input) * price.input
            + Double(usage.output) * price.output
            + Double(usage.cacheWrite5m) * price.input * 1.25
            + Double(usage.cacheWrite1h) * price.input * 2
            + Double(usage.cacheRead) * price.cacheRead
        if usage.fast { dollars *= 2 }
        return dollars * perToken
    }
}

/// Reads a transcript as it grows: each `update()` parses only the lines
/// added since the last one, so hovering over a Clawd in a long session
/// doesn't re-read megabytes every time.
final class TranscriptUsage {
    let url: URL
    private var offset: UInt64 = 0
    private var partial = Data()
    private var byMessage: [String: MessageUsage] = [:]
    private(set) var total = SessionUsage()

    init(url: URL) { self.url = url }

    private static let usageMarker = Data(#""usage""#.utf8)

    /// Catches up with the file. A file that shrank (rewritten) is read again
    /// from the start.
    func update() {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if size < offset { reset() }
        guard size > offset else { return }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return }
        offset += UInt64(data.count)
        var buffer = partial + data
        // Only whole lines; the last may still be being written.
        guard let lastNewline = buffer.lastIndex(of: 0x0A) else {
            partial = buffer
            return
        }
        partial = buffer[buffer.index(after: lastNewline)...]
        buffer = buffer[..<lastNewline]
        for line in buffer.split(separator: 0x0A) where line.range(of: Self.usageMarker) != nil {
            guard let (id, usage) = MessageUsage.parse(line: Data(line)) else { continue }
            if let old = byMessage[id] { remove(old) }
            byMessage[id] = usage
            add(usage)
        }
    }

    private func reset() {
        offset = 0
        partial = Data()
        byMessage = [:]
        total = SessionUsage()
    }

    private func add(_ usage: MessageUsage, sign: Int = 1) {
        total.input += sign * usage.input
        total.output += sign * usage.output
        total.cacheWrite5m += sign * usage.cacheWrite5m
        total.cacheWrite1h += sign * usage.cacheWrite1h
        total.cacheRead += sign * usage.cacheRead
        total.cost += Double(sign) * ModelPricing.cost(usage)
        if sign > 0 {
            total.models.insert(usage.model)
            if ModelPricing.price(for: usage.model)?.exact != true { total.guessedModels.insert(usage.model) }
        }
    }

    private func remove(_ usage: MessageUsage) { add(usage, sign: -1) }
}

/// Usage for sessions and subagents, read off the main thread.
final class UsageTracker {
    static let shared = UsageTracker()

    private let queue = DispatchQueue(label: "clawd.usage", qos: .utility)
    private var transcripts: [URL: TranscriptUsage] = [:]

    /// Where a subagent's transcript is, next to its session's.
    static func subagentTranscript(session transcript: URL, agentId: String) -> URL {
        subagentsDirectory(session: transcript).appendingPathComponent("agent-\(agentId).jsonl")
    }

    static func subagentsDirectory(session transcript: URL) -> URL {
        transcript.deletingPathExtension().appendingPathComponent("subagents")
    }

    /// The session's usage, its subagents' included, or with `agentId` just
    /// that subagent's. Calls back on the main queue.
    func usage(transcript: URL, agentId: String?, completion: @escaping (SessionUsage) -> Void) {
        queue.async {
            let result: SessionUsage
            if let agentId {
                result = self.read(Self.subagentTranscript(session: transcript, agentId: agentId))
            } else {
                let subagents = ((try? FileManager.default.contentsOfDirectory(
                    at: Self.subagentsDirectory(session: transcript), includingPropertiesForKeys: nil)) ?? [])
                    .filter { $0.pathExtension == "jsonl" }
                var sum = self.read(transcript)
                for url in subagents {
                    var usage = self.read(url)
                    usage.subagents = 1
                    sum = sum + usage
                }
                result = sum
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func read(_ url: URL) -> SessionUsage {
        let transcript = transcripts[url] ?? TranscriptUsage(url: url)
        transcripts[url] = transcript
        transcript.update()
        return transcript.total
    }
}

/// How usage reads in the hover card.
enum UsageFormat {
    /// 950 → "950", 12_345 → "12.3K", 4_560_000 → "4.56M".
    static func tokens(_ count: Int) -> String {
        switch count {
        case ..<1_000: return "\(count)"
        case ..<10_000: return String(format: "%.1fK", Double(count) / 1_000)
        case ..<1_000_000: return String(format: "%.0fK", Double(count) / 1_000)
        case ..<10_000_000: return String(format: "%.2fM", Double(count) / 1_000_000)
        default: return String(format: "%.1fM", Double(count) / 1_000_000)
        }
    }

    static func dollars(_ amount: Double) -> String {
        if amount > 0, amount < 0.01 { return "<$0.01" }
        return String(format: "$%.2f", amount)
    }

    /// "claude-opus-5-5" → "Opus 5.5"; anything else as it came.
    static func modelName(_ model: String) -> String {
        let id = ModelPricing.normalize(model)
        let parts = id.split(separator: "-").map(String.init)
        guard parts.first == "claude", parts.count >= 2 else { return model }
        let version = parts.dropFirst(2).filter { $0.allSatisfy(\.isNumber) }.joined(separator: ".")
        return ([parts[1].capitalized] + (version.isEmpty ? [] : [version])).joined(separator: " ")
    }

    /// The card's lines: title, cost and total, then the breakdown.
    static func lines(title: String, usage: SessionUsage, isSubagent: Bool) -> [String] {
        let models = usage.models.map(modelName).sorted().joined(separator: ", ")
        var first = title
        if !models.isEmpty { first += "  ·  " + models }
        let approx = usage.guessedModels.isEmpty ? "" : "≈ "
        var second = "\(approx)\(dollars(usage.cost))  ·  \(tokens(usage.totalTokens)) tokens"
        if !isSubagent, usage.subagents > 0 {
            second += "  ·  \(usage.subagents) subagent\(usage.subagents == 1 ? "" : "s")"
        }
        let third = "in \(tokens(usage.input))  ·  out \(tokens(usage.output))  ·  "
            + "cache \(tokens(usage.cacheRead)) read, \(tokens(usage.cacheWrite)) written"
        return [first, second, third]
    }
}
