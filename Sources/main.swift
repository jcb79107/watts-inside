import AppKit
import IOKit.ps
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private var source: CFRunLoopSource?
    private let menu = NSMenu()
    private var restoreError: String?
    private var menuIsOpen = false
    private var shownContent: [String] = []
    private var capacity: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item?.autosaveName = "WattsInsideBattery"
        item?.button?.title = "Watt’s Inside"
        item?.button?.imagePosition = .imageOnly
        menu.delegate = self
        item?.button?.target = self
        item?.button?.action = #selector(showMenu)
        item?.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            // This source is installed on the main run loop.
            MainActor.assumeIsolated {
                Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue().refresh()
            }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refresh), name: NSWorkspace.didWakeNotification, object: nil)
        // macOS can post this off the main thread, which would crash a direct call to refresh.
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
        updateCapacity()
    }

    private func updateCapacity() {
        Task {
            guard let line = await readCapacityLine() else { return }
            capacity = line
            if menuIsOpen { updateMenu() }
        }
    }

    @objc private func showMenu() {
        guard let button = item?.button else { return }
        let rightClick = NSApp.currentEvent?.type == .rightMouseDown || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        let selectedMenu: NSMenu
        if rightClick {
            selectedMenu = NSMenu()
            addQuitItem(to: selectedMenu)
        } else {
            selectedMenu = menu
        }
        // Temporarily attaching the menu preserves native status-item tracking and positioning.
        item?.menu = selectedMenu
        button.performClick(nil)
        item?.menu = nil
    }

    private func addQuitItem(to menu: NSMenu) {
        menu.addItem(withTitle: "Quit Watt’s Inside", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        updateMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuIsOpen = true
        updateCapacity()
    }

    func menuDidClose(_ menu: NSMenu) { menuIsOpen = false }

    private func updateMenu() {
        let battery = Battery.read()
        let smart = SmartCharge.shared.state()
        let title = battery.map { "Battery   \($0.percent)%" } ?? "Battery Unavailable"
        var lines = [title] + (battery?.detailLines(smart: smart, slowCharger: readSlowCharger()) ?? [])
        if battery != nil, let capacity { lines.append(capacity) }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { lines.append("Low Power Mode: On") }
        if source == nil { lines.append("Live updates unavailable; reopen to refresh") }
        let saved = SmartCharge.shared.savedLimit
        if saved != nil, let restoreError { lines.append("⚠︎ " + restoreError) }
        let action = saved.map { "Restore \($0)% Charge Limit" } ?? (battery?.canChargeToFull(smart) == true ? "Charge to Full Now" : nil)
        // Rebuilding an open menu drops its highlight, so skip updates that change nothing visible.
        let content = lines + [action ?? ""]
        if menuIsOpen, content == shownContent { return }
        shownContent = content
        menu.removeAllItems()
        // Disabled NSMenuItem titles are dimmed even with an explicit text color.
        let labels = lines.enumerated().map { index, text in
            let label = NSTextField(labelWithString: text)
            label.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: index == 0 ? .semibold : .regular)
            label.textColor = .labelColor
            label.sizeToFit()
            return label
        }
        let width = max(232, (labels.map { $0.frame.width }.max() ?? 0) + 28)
        let info = NSView(frame: NSRect(x: 0, y: 0, width: width, height: CGFloat(labels.count) * 24 + 8))
        for (index, label) in labels.enumerated() {
            label.frame.origin = NSPoint(x: 14, y: info.frame.height - CGFloat(index + 1) * 24)
            info.addSubview(label)
        }
        let heading = NSMenuItem()
        heading.view = info
        // Not a title: AppKit sizes the menu to fit titles even when a view replaces them.
        heading.setAccessibilityLabel(lines.joined(separator: ", "))
        menu.addItem(heading)
        menu.addItem(.separator())
        if let action {
            let charge = menu.addItem(withTitle: action, action: saved == nil ? #selector(chargeToFull) : #selector(restoreChargeLimit), keyEquivalent: "")
            charge.target = self
            // macOS 26 adds icons to the Settings and Quit items itself; earlier versions show none.
            if #available(macOS 26, *) {
                charge.image = NSImage(systemSymbolName: saved == nil ? "bolt" : "arrow.uturn.backward", accessibilityDescription: nil)
            }
            menu.addItem(.separator())
        }
        let settings = menu.addItem(withTitle: "Battery Settings…", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        addQuitItem(to: menu)
    }

    @objc func refresh() {
        let battery = Battery.read()
        do {
            try SmartCharge.shared.restoreIfFinished(battery: battery)
            restoreError = nil
        } catch { restoreError = "Couldn’t restore limit. Select Restore to retry." }
        let summary = battery?.summary ?? "Battery unavailable"
        let icon = batteryIcon(percent: battery?.percent, charging: battery?.charging ?? false, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        // The image includes a two-point leading inset for optical balance beside system icons.
        item?.length = icon.size.width + 10
        item?.button?.imageScaling = .scaleNone
        item?.button?.image = icon
        item?.button?.window?.title = "Watt’s Inside"
        item?.button?.toolTip = summary
        item?.button?.setAccessibilityLabel("Battery: \(summary)")
        item?.button?.setAccessibilityHelp("Open battery menu.")
        if menuIsOpen { updateMenu() }
    }

    @objc private func chargeToFull() {
        guard Battery.read()?.canChargeToFull(SmartCharge.shared.state()) == true else { return }
        do {
            try SmartCharge.shared.chargeToFullNow()
            refresh()
        } catch {
            if showAlert("Couldn’t Start Charging", error.localizedDescription, buttons: ["OK", "Battery Settings…"]) == .alertSecondButtonReturn { openSettings() }
        }
    }

    @objc private func restoreChargeLimit() {
        do {
            try SmartCharge.shared.restoreLimit()
            restoreError = nil
            refresh()
        } catch {
            restoreError = "Couldn’t restore limit. Select Restore to retry."
            if showAlert("Couldn’t Restore Charge Limit", "Your original limit is saved. Try Restore again or set it in Battery Settings.", buttons: ["Battery Settings…", "OK"]) == .alertFirstButtonReturn { openSettings() }
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            // Registering an app that was turned off in System Settings throws; the status check below handles it.
            if service.status != .requiresApproval {
                showAlert("Couldn’t Change Launch at Login", error.localizedDescription, buttons: ["OK"])
            }
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc private func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") else { return }
        if !NSWorkspace.shared.open(url) {
            showAlert("Open Battery Settings", "Open System Settings, then choose Battery.", buttons: ["OK"])
        }
    }

    @discardableResult
    private func showAlert(_ title: String, _ text: String, buttons: [String]) -> NSApplication.ModalResponse {
        // A menu-bar app is not active by default, so its alerts would open without keyboard focus.
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        for button in buttons { alert.addButton(withTitle: button) }
        return alert.runModal()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Drops the saved limit first if a newer one was chosen in System Settings.
        try? SmartCharge.shared.restoreIfFinished(battery: Battery.read())
        guard let saved = SmartCharge.shared.savedLimit else { return .terminateNow }
        do {
            try SmartCharge.shared.restoreLimit()
            return .terminateNow
        } catch {
            // Never trap the user: a macOS update could make every restore fail. The saved limit survives quitting.
            let choice = showAlert("Couldn’t Restore Charge Limit", "Your \(saved)% limit is saved, and Watt’s Inside will try again when you reopen it. You can also set it in Battery Settings.", buttons: ["Quit Anyway", "Cancel"])
            return choice == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let source { CFRunLoopSourceInvalidate(source) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
