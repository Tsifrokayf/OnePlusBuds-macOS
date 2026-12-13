import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Headless theme-store check: --store-test [productId] [color]
        if CommandLine.arguments.contains("--store-test") {
            let rest = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("--") }
            let pid = rest.first ?? "066810"
            let color = rest.count > 1 ? (Int(rest[1]) ?? -1) : -1
            NSApp.windows.forEach { $0.close() }
            Task { @MainActor in
                await StoreSmoke.run(productId: pid, color: color)
                NSApp.terminate(nil)
            }
            return
        }
        // --store-ui [pid] : open the theme store in a plain window so it can be screenshotted / checked
        if CommandLine.arguments.contains("--store-ui") {
            let rest = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("--") }
            if let pid = rest.first { UserDefaults.standard.set(pid, forKey: "storeUIPreset") }
            DispatchQueue.main.async {
                let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 720),
                                   styleMask: [.titled, .closable, .resizable, .miniaturizable],
                                   backing: .buffered, defer: false)
                win.title = tr("Theme store")
                win.contentViewController = NSHostingController(
                    rootView: ThemeStoreView().environmentObject(AppModel.shared ?? AppModel()))
                win.center()
                win.makeKeyAndOrderFront(nil)
            }
            return
        }
        // Make sure the Dock / app switcher always show our icon, even if LaunchServices has a stale cache.
        if let img = Bundle.main.image(forResource: "AppIcon")
            ?? Bundle.main.path(forResource: "icon", ofType: "png").flatMap({ NSImage(contentsOfFile: $0) }) {
            NSApp.applicationIconImage = img
        }
        // When started as a login item, stay in the menu bar without showing the window.
        let e = NSAppleEventManager.shared().currentAppleEvent
        let asLoginItem = e?.eventID == AEEventID(kAEOpenApplication)
            && e?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if asLoginItem || CommandLine.arguments.contains("--minimized") {
            DispatchQueue.main.async { NSApp.windows.forEach { $0.close() } }
        }
        Task { @MainActor in
            AppUpdater.shared.checkOnLaunchIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared?.markWidgetOffline()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach { AppModel.shared?.handleURL($0) }
    }
}

@main
struct OnePlusBudsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("OnePlus Buds", id: "main") {
            ContentView().environmentObject(model)
        }
        .defaultSize(width: 480, height: 780)

        Window("Packet Log", id: "log") {
            LogView().environmentObject(model)
        }

        Window("Theme store", id: "store") {
            ThemeStoreView().environmentObject(model)
        }
        .defaultSize(width: 860, height: 640)

        MenuBarExtra {
            MenuContent().environmentObject(model)
        } label: {
            Image(systemName: "earbuds")
        }
    }
}

struct MenuContent: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject private var updater = AppUpdater.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(m.title)
        Text(m.ready ? (m.batterySummary.isEmpty ? tr("Connected") : m.batterySummary) : tr("Not connected"))
        Divider()
        Button(tr("Show")) {
            m.onOpenMainWindow = { openWindow(id: "main") }
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button(tr("Preview popup")) {
            m.onOpenMainWindow = { openWindow(id: "main") }
            m.previewPopup()
        }
        Button(tr("Theme store")) {
            openWindow(id: "store")
            NSApp.activate(ignoringOtherApps: true)
        }
        if let rel = updater.availableRelease {
            Button(trf("Update available (v%@)", rel.version)) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                updater.dismissedTag = nil
            }
        } else {
            Button(tr("Check for updates")) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                Task { await updater.checkForUpdates(manual: true) }
            }
        }
        Toggle(tr("Liquid Glass"), isOn: $m.liquidGlass)
        Toggle(tr("Connect popup"), isOn: $m.showPopup)
        Toggle(tr("Start at login"), isOn: Binding(get: { m.startAtLogin }, set: { m.setStartAtLogin($0) }))
        Menu(tr("Language")) {
            Picker("", selection: $m.language) {
                ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
        }
        Divider()
        Button(tr("Quit")) {
            m.shutdown()
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
