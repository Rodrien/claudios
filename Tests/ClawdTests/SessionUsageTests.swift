#if canImport(XCTest)
import XCTest
@testable import Clawd

final class SessionUsageTests: XCTestCase {

    private func line(id: String, model: String = "claude-opus-5-5", input: Int = 10, output: Int = 100,
                      read: Int = 1_000, write: Int = 50, write1h: Int? = nil, speed: String? = nil,
                      type: String = "assistant") -> String {
        var usage: [String: Any] = ["input_tokens": input, "output_tokens": output,
                                    "cache_read_input_tokens": read, "cache_creation_input_tokens": write]
        if let write1h {
            usage["cache_creation"] = ["ephemeral_1h_input_tokens": write1h, "ephemeral_5m_input_tokens": write - write1h]
        }
        if let speed { usage["speed"] = speed }
        let object: [String: Any] = ["type": type, "message": ["id": id, "model": model, "usage": usage]]
        return String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    // MARK: - Parsing

    func testParse_readsUsageAndSplitsCacheWritesByTTL() throws {
        let parsed = try XCTUnwrap(MessageUsage.parse(line: Data(line(id: "m1", write: 50, write1h: 20).utf8)))
        XCTAssertEqual(parsed.id, "m1")
        XCTAssertEqual(parsed.usage.input, 10)
        XCTAssertEqual(parsed.usage.output, 100)
        XCTAssertEqual(parsed.usage.cacheRead, 1_000)
        XCTAssertEqual(parsed.usage.cacheWrite5m, 30)
        XCTAssertEqual(parsed.usage.cacheWrite1h, 20)
        let flat = try XCTUnwrap(MessageUsage.parse(line: Data(line(id: "m2", write: 50).utf8)))
        XCTAssertEqual(flat.usage.cacheWrite5m, 50, "no breakdown: the 5-minute TTL, the default")
    }

    func testParse_skipsOtherLinesAndSyntheticMessages() {
        XCTAssertNil(MessageUsage.parse(line: Data(line(id: "u", type: "user").utf8)))
        XCTAssertNil(MessageUsage.parse(line: Data(line(id: "s", model: "<synthetic>").utf8)))
        XCTAssertNil(MessageUsage.parse(line: Data("not json".utf8)))
    }

    // MARK: - Pricing

    func testPrice_matchesTheMostSpecificModelAndStripsDecorations() {
        XCTAssertEqual(ModelPricing.price(for: "claude-opus-5-6")?.price.input, 4)
        XCTAssertEqual(ModelPricing.price(for: "claude-opus-5")?.price.input, 5, "not Opus 5.6's price")
        XCTAssertEqual(ModelPricing.price(for: "claude-opus-4-6[1m]")?.price.output, 25)
        XCTAssertEqual(ModelPricing.price(for: "us.anthropic.claude-sonnet-4-6")?.price.input, 3)
        XCTAssertEqual(ModelPricing.price(for: "claude-sonnet-5-6-20260401")?.price.cacheRead, 0.10)
        XCTAssertEqual(ModelPricing.price(for: "claude-haiku-4-5@20251001")?.price.input, 1)
        XCTAssertEqual(ModelPricing.price(for: "claude-opus-5-5")?.exact, true)
        let guessed = ModelPricing.price(for: "claude-opus-4-1")
        XCTAssertEqual(guessed?.exact, false)
        XCTAssertEqual(guessed?.price.input, 5)
        XCTAssertNil(ModelPricing.price(for: "gpt-5"))
    }

    func testCost_addsEveryKindOfToken() {
        var usage = MessageUsage(model: "claude-opus-5-5")
        usage.input = 1_000_000
        usage.output = 1_000_000
        usage.cacheWrite5m = 1_000_000
        usage.cacheWrite1h = 1_000_000
        usage.cacheRead = 1_000_000
        // 4 + 20 + 4×1.25 + 4×2 + 0.20
        XCTAssertEqual(ModelPricing.cost(usage), 37.2, accuracy: 0.0001)
        usage.fast = true
        XCTAssertEqual(ModelPricing.cost(usage), 74.4, accuracy: 0.0001, "fast mode is twice the price")
    }

    func testCost_haikuLongPromptsCostMore() {
        var short = MessageUsage(model: "claude-haiku-5-5")
        short.input = 50_000
        var long = short
        long.cacheRead = 60_000
        XCTAssertEqual(ModelPricing.cost(short), 50_000 * 0.10 / 1e6, accuracy: 1e-9)
        XCTAssertEqual(ModelPricing.cost(long), (50_000 * 0.50 + 60_000 * 0.05) / 1e6, accuracy: 1e-9)
    }

    // MARK: - Reading a transcript

    func testTranscript_readsIncrementally_countsEachMessageOnce_andStartsOverIfRewritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("clawd-usage-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = line(id: "m1"), again = line(id: "m1"), second = line(id: "m2", model: "claude-sonnet-5-6")
        try Data((first + "\n" + #"{"type":"user"}"# + "\n" + again + "\n").utf8).write(to: url)
        let transcript = TranscriptUsage(url: url)
        transcript.update()
        XCTAssertEqual(transcript.total.output, 100, "one message, written once per content block")

        // A line still being written isn't read until it's whole.
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        let half = second.prefix(20), rest = second.dropFirst(20)
        handle.write(Data(half.utf8))
        transcript.update()
        XCTAssertEqual(transcript.total.output, 100)
        handle.write(Data((rest + "\n").utf8))
        try handle.close()
        transcript.update()
        XCTAssertEqual(transcript.total.output, 200)
        XCTAssertEqual(transcript.total.models, ["claude-opus-5-5", "claude-sonnet-5-6"])
        XCTAssertGreaterThan(transcript.total.cost, 0)

        try Data((line(id: "m3", output: 7) + "\n").utf8).write(to: url)
        transcript.update()
        XCTAssertEqual(transcript.total.output, 7, "rewritten from scratch")
    }

    func testSubagentTranscript_isNextToTheSessions() {
        let session = URL(fileURLWithPath: "/p/abc.jsonl")
        XCTAssertEqual(UsageTracker.subagentTranscript(session: session, agentId: "a12").path,
                       "/p/abc/subagents/agent-a12.jsonl")
    }

    // MARK: - Formatting

    func testFormat_tokensDollarsAndModelNames() {
        XCTAssertEqual(UsageFormat.tokens(950), "950")
        XCTAssertEqual(UsageFormat.tokens(1_234), "1.2K")
        XCTAssertEqual(UsageFormat.tokens(175_553), "176K")
        XCTAssertEqual(UsageFormat.tokens(4_560_000), "4.56M")
        XCTAssertEqual(UsageFormat.tokens(29_319_067), "29.3M")
        XCTAssertEqual(UsageFormat.dollars(12.887), "$12.89")
        XCTAssertEqual(UsageFormat.dollars(0.004), "<$0.01")
        XCTAssertEqual(UsageFormat.dollars(0), "$0.00")
        XCTAssertEqual(UsageFormat.modelName("claude-opus-5-5"), "Opus 5.5")
        XCTAssertEqual(UsageFormat.modelName("claude-haiku-4-5-20251001"), "Haiku 4.5")
        XCTAssertEqual(UsageFormat.modelName("claude-fable-5"), "Fable 5")
        XCTAssertEqual(UsageFormat.modelName("gpt-5"), "gpt-5")
    }

    func testFormat_cardLines() {
        var usage = SessionUsage(input: 294, output: 175_553, cacheWrite5m: 738_729, cacheRead: 28_404_491, cost: 12.8868)
        usage.models = ["claude-opus-5-5"]
        usage.subagents = 2
        XCTAssertEqual(UsageFormat.lines(title: "clawd-touchbar", usage: usage, isSubagent: false), [
            "clawd-touchbar  ·  Opus 5.5",
            "$12.89  ·  29.3M tokens  ·  2 subagents",
            "in 294  ·  out 176K  ·  cache 28.4M read, 739K written",
        ])
        usage.guessedModels = ["claude-opus-4-1"]
        XCTAssertTrue(UsageFormat.lines(title: "x", usage: usage, isSubagent: true)[1].hasPrefix("≈ $12.89"))
        XCTAssertFalse(UsageFormat.lines(title: "x", usage: usage, isSubagent: true)[1].contains("subagent"))
    }

    // MARK: - Where it comes from

    func testHookContext_readsTheTranscriptPath() throws {
        let json = #"{"session_id":"S","cwd":"/r","transcript_path":"/t/S.jsonl","hook_event_name":"Stop"}"#
        XCTAssertEqual(try HookContext.parse(json: Data(json.utf8)).transcriptPath, "/t/S.jsonl")
    }

    func testRegistry_usageSourceForSessionsAndSubagents() {
        final class NullStage: MascotStage {
            func addMascot(id: String, colorSlot: Int, isSubagent: Bool) {}
            func removeMascot(id: String) {}
            func set(state: ClawdState, tool: String?, mascot id: String) {}
        }
        let stage = NullStage()
        let registry = MascotRegistry(stage: stage)
        let stop = HookEvent.stop(.init(sessionId: "S", stopHookActive: nil))
        XCTAssertNil(registry.usageSource(forMascot: "S"))
        registry.handle(event: stop, context: HookContext(sessionId: "S", agentId: nil, agentType: nil,
                                                          cwd: "/r/clawd", transcriptPath: "/t/S.jsonl"))
        registry.handle(event: stop, context: HookContext(sessionId: "S", agentId: "a1", agentType: "Explore",
                                                          cwd: "/r/clawd", transcriptPath: "/t/other.jsonl"))
        XCTAssertEqual(registry.usageSource(forMascot: "S"),
                       .init(transcript: URL(fileURLWithPath: "/t/S.jsonl"), agentId: nil, title: "clawd"))
        XCTAssertEqual(registry.usageSource(forMascot: "S/a1"),
                       .init(transcript: URL(fileURLWithPath: "/t/S.jsonl"), agentId: "a1", title: "Subagent of clawd"))
        XCTAssertNil(registry.usageSource(forMascot: MascotRegistry.placeholderId))
    }
}
#endif
