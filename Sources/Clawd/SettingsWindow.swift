import AppKit

/// Clawd's Settings window: one toolbar tab per area, laid out like the
/// system's own settings (labels right-aligned beside their controls).
/// Every control acts immediately; there is no Apply. Each tab re-reads the
/// current values whenever it shows and after every change, so the window
/// never disagrees with the app (or with an edit made in settings.json).
final class SettingsWindow: NSWindowController, NSWindowDelegate {

    enum Pane: Int, CaseIterable {
        case general, desktopPet, appearance, hooks, advanced

        var title: String {
            switch self {
            case .general: return "General"
            case .desktopPet: return "Desktop Pet"
            case .appearance: return "Appearance"
            case .hooks: return "Hooks"
            case .advanced: return "Advanced"
            }
        }

        var symbol: String {
            switch self {
            case .general: return "gearshape"
            case .desktopPet: return "dock.rectangle"
            case .appearance: return "sparkles"
            case .hooks: return "link"
            case .advanced: return "wrench.and.screwdriver"
            }
        }
    }

    private let tabs = NSTabViewController()
    let panes: [SettingsPane]

    init(settings: AppSettings) {
        panes = [
            GeneralPane(settings: settings),
            DesktopPetPane(settings: settings),
            AppearancePane(settings: settings),
            HooksPane(settings: settings),
            AdvancedPane(settings: settings),
        ]
        tabs.tabStyle = .toolbar
        tabs.transitionOptions = [.crossfade, .allowUserInteraction]
        for (pane, kind) in zip(panes, Pane.allCases) {
            pane.title = kind.title
            let item = NSTabViewItem(viewController: pane)
            item.label = kind.title
            item.image = NSImage(systemSymbolName: kind.symbol, accessibilityDescription: kind.title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Brings the window forward, on `pane` if given.
    func show(_ pane: Pane? = nil) {
        if let pane { tabs.selectedTabViewItemIndex = pane.rawValue }
        refreshAll()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    var selectedPane: Pane { Pane(rawValue: tabs.selectedTabViewItemIndex) ?? .general }

    /// Coming back to the window picks up changes made elsewhere (the Touch
    /// Bar's pause button, a hand edit of settings.json).
    func windowDidBecomeKey(_ notification: Notification) {
        refreshAll()
    }

    private func refreshAll() {
        for pane in panes where pane.isViewLoaded { pane.refresh() }
    }
}

// MARK: - Panes

/// One tab. Subclasses build their rows in `build()` and sync their
/// controls in `refresh()`.
class SettingsPane: NSViewController {
    let settings: AppSettings
    static let width: CGFloat = 540
    /// Widest a caption under a control may be.
    static let captionWidth: CGFloat = 360
    static let labelColumnWidth: CGFloat = 130

    init(settings: AppSettings) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
        let content = build()
        content.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -24),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            content.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -24),
            root.widthAnchor.constraint(equalToConstant: Self.width),
        ])
        view = root
        refresh()
        preferredContentSize = root.fittingSize
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refresh()
    }

    func build() -> NSView { NSView() }
    func refresh() {}

    // MARK: Building blocks

    /// Rows of (label, control). A nil label leaves the left column empty,
    /// for a second control or a caption under the one above.
    func form(_ rows: [(String?, NSView)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { label, control in
            [label.map(Self.rowLabel) ?? NSGridCell.emptyContentView, control]
        })
        grid.column(at: 0).xPlacement = .trailing
        // One label width on every tab, so controls line up when switching.
        grid.column(at: 0).width = Self.labelColumnWidth
        grid.rowAlignment = .firstBaseline
        grid.columnSpacing = 8
        grid.rowSpacing = 8
        return grid
    }

    /// Extra space above row `index`, to separate groups.
    func gap(_ grid: NSGridView, before index: Int, _ points: CGFloat = 12) {
        grid.row(at: index).topPadding = points
    }

    static func rowLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.alignment = .right
        return label
    }

    static func caption(_ text: String = "") -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = captionWidth
        return label
    }
}

final class GeneralPane: SettingsPane {
    let touchBarCheckbox = NSButton()
    let menuBarCheckbox = NSButton()
    let displayCaption = SettingsPane.caption()
    let loginCheckbox = NSButton()
    let loginCaption = SettingsPane.caption()
    let updateCheckbox = NSButton()
    /// Only counts, and can only be changed, while `updateCheckbox` is on.
    let autoInstallCheckbox = NSButton()
    let checkNowButton = NSButton(title: "Check Now", target: nil, action: nil)
    let updateCaption = SettingsPane.caption()
    private var grid: NSGridView?

    /// The running version, and when Claudios last looked for a newer one.
    static func updateCaption(version: String, canUpdate: Bool, checks: Bool = true,
                              lastCheck: Date?, now: Date = Date()) -> String {
        guard canUpdate else {
            return "Claudios \(version), built from source. Pull and rebuild to update it."
        }
        guard checks else {
            return "Claudios \(version). Automatic updates are off; Claudios only looks when you click Check Now."
        }
        guard let lastCheck else { return "Claudios \(version). Not checked for updates yet." }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "en_US")
        let ago = now.timeIntervalSince(lastCheck) < 60
            ? "just now" : formatter.localizedString(for: lastCheck, relativeTo: now)
        return "Claudios \(version). Last checked \(ago)."
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "(unknown version)"
    }

    /// What the caption under "Show Clawd on" says.
    static func displayCaption(hasTouchBar: Bool, touchBar: Bool, menuBar: Bool) -> String {
        if !hasTouchBar {
            return "This Mac has no Touch Bar, so Claudios lives in the menu bar. Try a desktop pet to see Clawds walk."
        }
        switch (touchBar, menuBar) {
        case (true, true):
            return "Clawds walk on the Touch Bar; the menu bar icon lists your sessions. Tap Clawd's logo in the Control Strip to hand the Touch Bar back for a moment."
        case (true, false):
            return "No menu bar icon. To come back here, open Claudios again from Applications or Spotlight. Tap Clawd's logo in the Control Strip to hand the Touch Bar back for a moment."
        default:
            return "The Touch Bar goes back to other apps. Claudios keeps tracking your sessions in the menu bar."
        }
    }

    override func build() -> NSView {
        for (button, title, action) in [
            (touchBarCheckbox, "Touch Bar", #selector(toggleTouchBar)),
            (menuBarCheckbox, "Menu bar", #selector(toggleMenuBar)),
            (loginCheckbox, "Launch Claudios at login", #selector(toggleLogin)),
            (updateCheckbox, "Check for updates every day", #selector(toggleUpdates)),
            (autoInstallCheckbox, "Install updates automatically", #selector(toggleAutoInstall)),
        ] {
            button.setButtonType(.switch)
            button.title = title
            button.target = self
            button.action = action
        }
        checkNowButton.bezelStyle = .rounded
        checkNowButton.target = self
        checkNowButton.action = #selector(checkNow)
        let grid = form([
            ("Show Clawd on:", touchBarCheckbox),
            (nil, menuBarCheckbox),
            (nil, displayCaption),
            ("Startup:", loginCheckbox),
            (nil, loginCaption),
            ("Updates:", updateCheckbox),
            (nil, autoInstallCheckbox),
            (nil, updateCaption),
            (nil, checkNowButton),
        ])
        gap(grid, before: 3)
        gap(grid, before: 5)
        self.grid = grid
        return grid
    }

    override func refresh() {
        let touchBar = settings.showOnTouchBar()
        let menuBar = settings.showInMenuBar()
        touchBarCheckbox.state = touchBar ? .on : .off
        menuBarCheckbox.state = menuBar ? .on : .off
        // Clawd always shows somewhere: whichever box is the only one checked
        // can't be unchecked.
        touchBarCheckbox.isEnabled = settings.hasTouchBar && !(touchBar && !menuBar)
        menuBarCheckbox.isEnabled = touchBar
        touchBarCheckbox.toolTip = settings.hasTouchBar ? nil : "This Mac has no Touch Bar"
        menuBarCheckbox.toolTip = touchBar ? nil : "Claudios needs the menu bar while it's off the Touch Bar"
        displayCaption.stringValue = Self.displayCaption(
            hasTouchBar: settings.hasTouchBar, touchBar: touchBar, menuBar: menuBar)
        let login = settings.launchAtLogin()
        loginCheckbox.state = login == .off ? .off : .on
        loginCaption.stringValue = login == .needsApproval
            ? "Waiting for your approval in System Settings › General › Login Items."
            : ""
        loginCaption.isHidden = login != .needsApproval
        grid?.row(at: 4).isHidden = login != .needsApproval
        let updates = settings.updates
        let checks = updates?.checksAutomatically() ?? false
        updateCheckbox.state = checks ? .on : .off
        updateCheckbox.isEnabled = updates != nil
        autoInstallCheckbox.state = checks && updates?.installsAutomatically() == true ? .on : .off
        autoInstallCheckbox.isEnabled = checks
        checkNowButton.isEnabled = updates != nil
        updateCaption.stringValue = Self.updateCaption(
            version: Self.version, canUpdate: updates != nil, checks: checks, lastCheck: updates?.lastCheck())
    }

    @objc private func toggleUpdates() {
        settings.updates?.setChecksAutomatically(updateCheckbox.state == .on)
        refresh()
    }

    @objc private func toggleAutoInstall() {
        settings.updates?.setInstallsAutomatically(autoInstallCheckbox.state == .on)
        refresh()
    }

    @objc private func checkNow() {
        settings.updates?.checkNow()
        refresh()
    }

    @objc private func toggleTouchBar() {
        settings.setShowOnTouchBar(touchBarCheckbox.state == .on)
        refresh()
    }

    @objc private func toggleMenuBar() {
        settings.setShowInMenuBar(menuBarCheckbox.state == .on)
        refresh()
    }

    @objc private func toggleLogin() {
        settings.setLaunchAtLogin(loginCheckbox.state == .on)
        refresh()
    }
}

final class DesktopPetPane: SettingsPane {
    let placementPopup = NSPopUpButton()
    let placementCaption = SettingsPane.caption()
    /// Only counts, and can only be changed, with Beside the Dock.
    let sidePopup = NSPopUpButton()
    let sizePopup = NSPopUpButton()

    static func describe(_ placement: DesktopPetPlacement, side: DesktopPetSide) -> String {
        switch placement {
        case .off: return "No Clawds on the desktop."
        case .alongDock: return "Clawds walk along the bottom of the screen, standing on top of the Dock."
        case .besideDock:
            switch side {
            case .both: return "Clawds stay in the empty space left and right of the Dock, never over its icons."
            case .left: return "Clawds stay in the empty space left of the Dock, never over its icons."
            case .right: return "Clawds stay in the empty space right of the Dock, never over its icons."
            }
        }
    }

    static func title(_ side: DesktopPetSide) -> String {
        switch side {
        case .both: return "Both Sides"
        case .left: return "Left Side"
        case .right: return "Right Side"
        }
    }

    static func title(_ placement: DesktopPetPlacement) -> String {
        switch placement {
        case .off: return "Off"
        case .alongDock: return "Along the Dock"
        case .besideDock: return "Beside the Dock"
        }
    }

    override func build() -> NSView {
        for placement in DesktopPetPlacement.allCases {
            placementPopup.addItem(withTitle: Self.title(placement))
            placementPopup.lastItem?.representedObject = placement.rawValue
        }
        placementPopup.target = self
        placementPopup.action = #selector(choosePlacement)
        for side in DesktopPetSide.allCases {
            sidePopup.addItem(withTitle: Self.title(side))
            sidePopup.lastItem?.representedObject = side.rawValue
        }
        sidePopup.target = self
        sidePopup.action = #selector(chooseSide)
        for size in DesktopPetSize.allCases {
            sizePopup.addItem(withTitle: "\(size.title) (~\(size.approximateHeight) pt)")
            sizePopup.lastItem?.representedObject = size.rawValue
        }
        sizePopup.target = self
        sizePopup.action = #selector(chooseSize)
        let note = Self.caption("The same Clawds as on the Touch Bar, on any Mac. Click one to jump to its session. They hide while an app is full screen.")
        let grid = form([
            ("Placement:", placementPopup),
            (nil, placementCaption),
            ("Side:", sidePopup),
            ("Size:", sizePopup),
            (nil, note),
        ])
        gap(grid, before: 2)
        gap(grid, before: 4, 16)
        return grid
    }

    override func refresh() {
        let placement = settings.desktopPet()
        placementPopup.selectItem(at: DesktopPetPlacement.allCases.firstIndex(of: placement) ?? 0)
        let side = settings.desktopPetSide()
        placementCaption.stringValue = Self.describe(placement, side: side)
        sidePopup.selectItem(at: DesktopPetSide.allCases.firstIndex(of: side) ?? 0)
        sidePopup.isEnabled = placement == .besideDock
        sidePopup.toolTip = sidePopup.isEnabled ? nil : "Only with Beside the Dock"
        sizePopup.selectItem(at: DesktopPetSize.allCases.firstIndex(of: settings.desktopPetSize()) ?? 0)
        sizePopup.isEnabled = placement != .off
    }

    @objc private func choosePlacement() {
        guard let raw = placementPopup.selectedItem?.representedObject as? String,
              let placement = DesktopPetPlacement(rawValue: raw) else { return }
        settings.setDesktopPet(placement)
        refresh()
    }

    @objc private func chooseSide() {
        guard let raw = sidePopup.selectedItem?.representedObject as? String,
              let side = DesktopPetSide(rawValue: raw) else { return }
        settings.setDesktopPetSide(side)
        refresh()
    }

    @objc private func chooseSize() {
        guard let raw = sizePopup.selectedItem?.representedObject as? String,
              let size = DesktopPetSize(rawValue: raw) else { return }
        settings.setDesktopPetSize(size)
        refresh()
    }
}

final class AppearancePane: SettingsPane {
    let seasonalCheckbox = NSButton()
    /// Only counts, and can only be changed, while `seasonalCheckbox` is on.
    let mixedCheckbox = NSButton()
    let seasonalCaption = SettingsPane.caption()
    let playfulCheckbox = NSButton()
    let playfulCaption = SettingsPane.caption()
    /// Today, for the caption; tests pin it.
    var today: () -> Date = { Date() }

    /// What Clawds wear on `date`, or what's next and when.
    static func seasonalCaption(enabled: Bool, mixed: Bool = false, on date: Date,
                                calendar: Calendar = Outfit.calendar) -> String {
        if mixed {
            return enabled
                ? "Each Clawd wears an outfit picked at random, whatever the date."
                : "Clawds won't dress up. Check to give each one a random outfit, whatever the date."
        }
        if let outfit = Outfit.inSeason(on: date, calendar: calendar) {
            let until = "for \(outfit.occasion) until \(outfit.season.last.name)"
            return enabled
                ? "Clawds are wearing \(outfit.plural) \(until). Uncheck to take them off."
                : "Check to give every Clawd \(outfit.singular) \(until)."
        }
        guard let next = Outfit.next(after: date, calendar: calendar) else { return "" }
        let when = "\(next.plural) for \(next.occasion), \(next.season.first.name) to \(next.season.last.name)"
        return enabled ? "Next up: \(when)." : "Clawds won't dress up. Check to get \(when)."
    }

    override func build() -> NSView {
        seasonalCheckbox.setButtonType(.switch)
        seasonalCheckbox.title = "Dress up for the season"
        seasonalCheckbox.target = self
        seasonalCheckbox.action = #selector(toggleSeasonal)
        mixedCheckbox.setButtonType(.switch)
        mixedCheckbox.title = "Mix all outfits, all year"
        mixedCheckbox.target = self
        mixedCheckbox.action = #selector(toggleMixed)
        playfulCheckbox.setButtonType(.switch)
        playfulCheckbox.title = "High-five when they meet"
        playfulCheckbox.target = self
        playfulCheckbox.action = #selector(togglePlayful)
        let grid = form([
            ("Seasonal Clawds:", seasonalCheckbox),
            (nil, mixedCheckbox),
            (nil, seasonalCaption),
            ("Playful Clawds:", playfulCheckbox),
            (nil, playfulCaption),
        ])
        gap(grid, before: 3, 16)
        return grid
    }

    static func playfulCaption(enabled: Bool) -> String {
        enabled
            ? "Idle Clawds high-five when they meet, and show off now and then. Busy ones turn back."
            : "Clawds that bump into each other turn back without stopping."
    }

    override func refresh() {
        let enabled = settings.seasonalClawds()
        seasonalCheckbox.state = enabled ? .on : .off
        let mixed = settings.mixedOutfits()
        mixedCheckbox.state = mixed ? .on : .off
        mixedCheckbox.isEnabled = enabled
        seasonalCaption.stringValue = Self.seasonalCaption(enabled: enabled, mixed: mixed, on: today())
        let playful = settings.playfulClawds()
        playfulCheckbox.state = playful ? .on : .off
        playfulCaption.stringValue = Self.playfulCaption(enabled: playful)
    }

    @objc private func togglePlayful() {
        settings.setPlayfulClawds(playfulCheckbox.state == .on)
        refresh()
    }

    @objc private func toggleMixed() {
        settings.setMixedOutfits(mixedCheckbox.state == .on)
        refresh()
    }

    @objc private func toggleSeasonal() {
        settings.setSeasonalClawds(seasonalCheckbox.state == .on)
        refresh()
    }
}

final class HooksPane: SettingsPane {
    private(set) lazy var hookPanel = HookSetupPanel()

    override func build() -> NSView {
        let intro = Self.caption("Claudios hears from Claude Code through hooks in ~/.claude/settings.json. Install them here, or use the Claudios plugin for Claude Code instead (one or the other, not both).")
        intro.preferredMaxLayoutWidth = HookSetupPanel.size.width
        let manual = NSButton(title: "Set Up by Hand…", target: self, action: #selector(showManualSetup))
        manual.bezelStyle = .rounded
        let manualNote = Self.caption("Copy the hooks snippet into settings.json yourself.")
        let manualRow = NSStackView(views: [manual, manualNote])
        manualRow.alignment = .firstBaseline
        manualRow.spacing = 8
        let stack = NSStackView(views: [intro, hookPanel, manualRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.setCustomSpacing(4, after: hookPanel)
        return stack
    }

    override func refresh() {
        hookPanel.refresh()
    }

    @objc private func showManualSetup() {
        settings.showManualSetup()
    }
}

final class AdvancedPane: SettingsPane {
    let demoCheckbox = NSButton()
    let demoCaption = SettingsPane.caption()

    override func build() -> NSView {
        demoCheckbox.setButtonType(.switch)
        demoCheckbox.title = "Cycle every Clawd through all ten states"
        demoCheckbox.target = self
        demoCheckbox.action = #selector(toggleDemo)
        return form([
            ("Demo mode:", demoCheckbox),
            (nil, demoCaption),
        ])
    }

    override func refresh() {
        demoCheckbox.state = settings.isDemoRunning() ? .on : .off
        demoCheckbox.isEnabled = settings.canRunDemo || settings.isDemoRunning()
        demoCaption.stringValue = settings.canRunDemo
            ? "Two seconds per state, for recording or checking sprites. Same as launching with CLAWD_DEMO_CYCLE=1."
            : "Needs Clawds on the Touch Bar or the desktop. Turn one on first."
    }

    @objc private func toggleDemo() {
        settings.setDemoRunning(demoCheckbox.state == .on)
        refresh()
    }
}
