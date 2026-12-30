import Foundation
import Observation
import QuotaBarCore

@MainActor
@Observable
final class AppModel {
    private(set) var display: UsageDisplay
    private(set) var antigravity: AntigravityDisplay
    private(set) var gpt: GPTDisplay
    private(set) var vendor: VendorID
    let languages = LanguagePreference()
    let percentMode = PercentModePreference()
    let visibility = MenuBarVisibilityPreference()
    let workflow = WorkflowPreference()
    let alerts = AlertPreference()
    let burnStore = QuotaBurnStore()
    let notifier = QuotaNotifier()
    var burnHistory: BurnHistoryData = BurnHistoryData()
    var alertState: QuotaAlertState = QuotaAlertState()
    var powerState: PowerState = PowerState()
    var launchAtLogin: Bool = LaunchAtLoginService.isEnabled
    private(set) var phases: [MenuBarSlotKind: HoverPhase] = [:]
    private(set) var isRefreshing = false
    var onChange: () -> Void = {}
    var onLanguageChanged: () -> Void = {}

    private var cursorSuccess: Date?
    private var antigravitySuccess: Date?
    var gptSuccess: Date?
    private(set) var generation = 0
    private let store: any SnapshotPersisting
    private let antigravityStore: AntigravitySnapshotStore
    private let selection: VendorSelectionStore
    private let reader: CursorSessionReader
    private let client: PeriodUsageClient
    private let antigravitySession: AntigravitySessionReader
    private let antigravityClient: AntigravityUsageClient
    let gptClient: GPTUsageClient
    let gptStore: GPTSnapshotStore

    init(
        store: any SnapshotPersisting,
        antigravityStore: AntigravitySnapshotStore,
        selection: VendorSelectionStore,
        reader: CursorSessionReader,
        client: PeriodUsageClient,
        antigravitySession: AntigravitySessionReader,
        antigravityClient: AntigravityUsageClient,
        gptClient: GPTUsageClient,
        gptStore: GPTSnapshotStore
    ) {
        self.store = store
        self.antigravityStore = antigravityStore
        self.selection = selection
        self.reader = reader
        self.client = client
        self.antigravitySession = antigravitySession
        self.antigravityClient = antigravityClient
        self.gptClient = gptClient
        self.gptStore = gptStore
        vendor = selection.load()
        if let cached = store.load() {
            display = .ready(cached)
        } else {
            display = .signedOut
        }
        if let cached = antigravityStore.load() {
            antigravity = .ready(cached)
        } else {
            antigravity = .signedOut
        }
        if let cached = gptStore.load() {
            gpt = .ready(cached)
        } else {
            gpt = .signedOut
        }
        burnHistory = burnStore.load()
        alertState.recoveryWatches = alerts.recoveryWatches
        languages.onChange = { [weak self] in
            self?.onLanguageChanged()
            self?.onChange()
        }
        percentMode.onChange = { [weak self] in
            self?.exportStatusIfEnabled()
            self?.onChange()
        }
        visibility.onChange = { [weak self] in self?.onChange() }
        workflow.onChange = { [weak self] in
            guard let self else { return }
            self.exportStatusIfEnabled()
            self.onChange()
            if self.workflow.current.scope == .allVendors {
                Task { await self.refresh(reason: .vendorChanged) }
            }
        }
        alerts.onChange = { [weak self] in
            guard let self else { return }
            if self.alerts.settings.threshold != .off || self.alerts.settings.autoNotifyOnRecovery || self.alerts.settings.notifyOnLoginExpired {
                self.notifier.requestAuthorizationIfNeeded()
            }
            self.alertState.recoveryWatches = self.alerts.recoveryWatches
            self.onChange()
        }
    }

    func slots(now: Date = Date()) -> [MenuBarSlot] {
        MenuBarSlotBuilder.slots(
            vendor: vendor,
            cursor: display,
            antigravity: antigravity,
            gpt: gpt,
            visibility: visibility.current,
            mode: percentMode.current,
            now: now
        )
    }

    func tickMenuBar() {
        onChange()
    }

    func send(_ slot: MenuBarSlotKind, _ event: HoverEvent) {
        phases = SlotFocus.apply(phases: phases, slot: slot, event: event)
        onChange()
    }

    func prunePhases(keeping active: [MenuBarSlotKind]) {
        phases = SlotFocus.pruning(phases: phases, keeping: active)
    }

    func select(_ next: VendorID) {
        guard next != vendor else { return }
        generation += 1
        vendor = next
        selection.save(next)
        phases.removeAll()
        onChange()
        Task { await refresh(reason: .vendorChanged) }
    }

    func manualRefresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        Task {
            defer { isRefreshing = false }
            await refresh(reason: .manual)
        }
    }

    func refresh(reason: RefreshReason) async {
        let targets = vendorsForRefresh(reason: reason)
        guard !targets.isEmpty else { return }
        if targets.count == 1, let single = targets.first {
            await refreshVendor(single, reason: reason)
        } else {
            let tasks = targets.map { target in
                Task { await self.refreshVendor(target, reason: reason) }
            }
            for task in tasks {
                await task.value
            }
        }
        handlePostRefreshEffects()
    }

    private func refreshVendor(_ target: VendorID, reason: RefreshReason) async {
        switch target {
        case .cursor:
            await refreshCursor(reason)
        case .antigravity:
            await refreshAntigravity(reason)
        case .gpt:
            await refreshGPT(reason)
        }
    }

    private var antigravityInterval: TimeInterval {
        switch antigravity {
        case .loginExpired:
            return RefreshPolicy.loginExpiredInterval
        case .encryptedLogin:
            return RefreshPolicy.encryptedLoginInterval
        case .ready, .signedOut, .unavailable:
            return RefreshPolicy.timerInterval
        }
    }

    func timerInterval() -> TimeInterval {
        switch vendor {
        case .cursor:
            return RefreshPolicy.timerInterval(for: display)
        case .antigravity:
            return antigravityInterval
        case .gpt:
            if case .loginExpired = gpt {
                return RefreshPolicy.loginExpiredInterval
            }
            return RefreshPolicy.timerInterval
        }
    }

    private func refreshCursor(_ reason: RefreshReason) async {
        let started = generation
        let now = Date()
        guard RefreshPolicy.shouldRefresh(lastSuccess: cursorSuccess, now: now, reason: reason) else { return }
        let session: SessionReadResult
        do {
            session = try reader.read()
        } catch {
            return
        }
        guard shouldApplyRefresh(startedVendor: .cursor, startedGeneration: started) else { return }
        let token: String
        switch session {
        case .notSignedIn:
            setDisplay(DisplayUpdate.signedOut())
            return
        case .sealed:
            setDisplay(.encryptedLogin)
            return
        case .token(let value):
            token = value
        }
        let refreshToken = try? reader.readRefreshToken()
        let sessionUserId = try? reader.readSessionUserId()
        let accessToken = CursorToken.sessionToken(from: token)
        let usableRefresh = refreshToken.map { CursorToken.sessionToken(from: $0) }
        do {
            let prepared = try await client.fetchPrepared(
                accessToken: accessToken,
                refreshToken: usableRefresh,
                sessionUserId: sessionUserId,
                now: now,
                calendar: .current
            )
            guard shouldApplyRefresh(startedVendor: .cursor, startedGeneration: started) else { return }
            if prepared.accessToken != accessToken || prepared.refreshToken != usableRefresh {
                try? reader.updateTokens(accessToken: prepared.accessToken, refreshToken: prepared.refreshToken)
            }
            cursorSuccess = prepared.snapshot.fetchedAt
            let merged = DisplayUpdate.merged(previous: currentSnapshot ?? store.load(), incoming: prepared.snapshot)
            setDisplay(DisplayUpdate.success(merged))
            store.save(merged)
        } catch UsageClientError.loginExpired {
            guard shouldApplyRefresh(startedVendor: .cursor, startedGeneration: started) else { return }
            setDisplay(.loginExpired)
        } catch {
            guard shouldApplyRefresh(startedVendor: .cursor, startedGeneration: started) else { return }
            setDisplay(DisplayUpdate.keepingLastSnapshot(current: display, cached: store.load()))
        }
    }

    private func refreshAntigravity(_ reason: RefreshReason) async {
        let started = generation
        let now = Date()
        guard RefreshPolicy.shouldRefresh(lastSuccess: antigravitySuccess, now: now, reason: reason) else { return }
        let session = antigravitySession.read()
        guard shouldApplyRefresh(startedVendor: .antigravity, startedGeneration: started) else { return }
        if session.needsHubBeforeCloud, let snapshot = await antigravityClient.fetchFromRunningHub(now: now) {
            guard shouldApplyRefresh(startedVendor: .antigravity, startedGeneration: started) else { return }
            antigravitySuccess = snapshot.fetchedAt
            setAntigravity(.ready(snapshot))
            antigravityStore.save(snapshot)
            return
        }
        let credential: AntigravityCredential
        let source: AntigravityLoginSource
        switch session {
        case .missing:
            setAntigravity(.signedOut)
            return
        case .sealed:
            setAntigravity(.encryptedLogin)
            return
        case .token(let value, let loginSource):
            credential = value
            source = loginSource
        }
        do {
            let snapshot = try await antigravityClient.fetch(credential: credential, source: source, now: now)
            guard shouldApplyRefresh(startedVendor: .antigravity, startedGeneration: started) else { return }
            antigravitySuccess = snapshot.fetchedAt
            setAntigravity(.ready(snapshot))
            antigravityStore.save(snapshot)
        } catch UsageClientError.unauthorized {
            guard shouldApplyRefresh(startedVendor: .antigravity, startedGeneration: started) else { return }
            setAntigravity(.loginExpired)
        } catch {
            guard shouldApplyRefresh(startedVendor: .antigravity, startedGeneration: started) else { return }
            if case .ready(var previous) = antigravity {
                previous.stale = true
                setAntigravity(.ready(previous))
            } else if var cached = antigravityStore.load() {
                cached.stale = true
                setAntigravity(.ready(cached))
            } else {
                setAntigravity(.unavailable)
            }
        }
    }

    private var currentSnapshot: UsageSnapshot? {
        if case .ready(let snapshot) = display { return snapshot }
        return nil
    }

    private func setDisplay(_ newValue: UsageDisplay) {
        display = newValue
        onChange()
    }

    private func setAntigravity(_ newValue: AntigravityDisplay) {
        antigravity = newValue
        onChange()
    }

    func setGPT(_ newValue: GPTDisplay) {
        gpt = newValue
        onChange()
    }
}
