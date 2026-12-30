import AppKit
import QuotaBarCore

/// 入口不放在名为 `main.swift` 的文件里。Swift 6.3 会把该文件名当成顶层代码，从而拒绝 `@main`。
/// LSUIElement 与 accessory 同时设置，应用不进入 Dock。
@main
enum QuotaBarMain {
    @MainActor
    private static var delegate: AppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var menuBar: MenuBarController?
    private var refresher: RefreshLoop?
    private var mainMenu: AppMainMenuController?
    private let redirects = RefuseRedirects()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration, delegate: redirects, delegateQueue: nil)
        let model = AppModel(
            store: UserDefaultsSnapshotStore(),
            antigravityStore: AntigravitySnapshotStore(),
            selection: VendorSelectionStore(),
            reader: CursorSessionReader(),
            client: PeriodUsageClient(http: URLSessionHTTP(session: session)),
            antigravitySession: AntigravityLiveSession.reader(),
            antigravityClient: AntigravityUsageClient(http: URLSessionHTTP(session: session)),
            gptClient: GPTUsageClient(
                http: URLSessionHTTP(session: session),
                reader: GPTSessionReader(paths: .live())
            ),
            gptStore: GPTSnapshotStore()
        )
        self.model = model
        let appMenu = AppMainMenuController(
            onRefresh: { [weak model] in model?.manualRefresh() },
            onSelectVendor: { [weak model] target in model?.select(target) },
            onTogglePercentMode: { [weak model] in
                guard let model else { return }
                model.percentMode.select(model.percentMode.current == .used ? .remaining : .used)
            },
            onQuit: { [weak model] in model?.quitApp() }
        )
        appMenu.install()
        model.onLanguageChanged = { [weak appMenu] in appMenu?.refreshTitles() }
        mainMenu = appMenu
        menuBar = MenuBarController(model: model)
        let refresher = RefreshLoop(model: model)
        refresher.start()
        self.refresher = refresher
    }
}
