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
    private(set) var phases: [Meter: HoverPhase]
    private(set) var isRefreshing = false
    var onChange: () -> Void = {}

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
        phases = Dictionary(uniqueKeysWithValues: Meter.allCases.map { ($0, HoverPhase.idle) })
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
        languages.onChange = { [weak self] in self?.onChange() }
        percentMode.onChange = { [weak self] in self?.onChange() }
    }

    func labels() -> [StatusItemLabel] {
        let mode = percentMode.current
        switch vendor {
        case .cursor:
            return DisplayUpdate.labels(for: display, mode: mode)
        case .gpt:
            return GPTMenuLabel.labels(for: gpt, mode: mode)
        case .antigravity:
            switch antigravity {
            case .ready(let snapshot):
                return [
                    MenuBarLabel.gemini(snapshot.boards.gemini, mode: mode),
                    MenuBarLabel.claudeAndGPT(snapshot.boards.other, mode: mode),
                ]
            case .signedOut, .loginExpired, .encryptedLogin, .unavailable:
                return MenuBarLabel.antigravityPlaceholders()
            }
        }
    }

    func send(_ meter: Meter, _ event: HoverEvent) {
        phases = MeterFocus.apply(phases: phases, meter: meter, event: event)
        onChange()
    }

    func select(_ next: VendorID) {
        guard next != vendor else { return }
        generation += 1
        vendor = next
        selection.save(next)
        for meter in Meter.allCases {
            phases[meter] = .idle
        }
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
        switch vendor {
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
        guard RefreshGate.shouldApply(startedVendor: .cursor, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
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
            guard RefreshGate.shouldApply(startedVendor: .cursor, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
            if prepared.accessToken != accessToken || prepared.refreshToken != usableRefresh {
                try? reader.updateTokens(accessToken: prepared.accessToken, refreshToken: prepared.refreshToken)
            }
            cursorSuccess = prepared.snapshot.fetchedAt
            let merged = DisplayUpdate.merged(previous: currentSnapshot ?? store.load(), incoming: prepared.snapshot)
            setDisplay(DisplayUpdate.success(merged))
            store.save(merged)
        } catch UsageClientError.loginExpired {
            guard RefreshGate.shouldApply(startedVendor: .cursor, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
            setDisplay(.loginExpired)
        } catch {
            guard RefreshGate.shouldApply(startedVendor: .cursor, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
            setDisplay(DisplayUpdate.keepingLastSnapshot(current: display, cached: store.load()))
        }
    }

    private func refreshAntigravity(_ reason: RefreshReason) async {
        let started = generation
        let now = Date()
        guard RefreshPolicy.shouldRefresh(lastSuccess: antigravitySuccess, now: now, reason: reason) else { return }
        let session = antigravitySession.read()
        guard RefreshGate.shouldApply(startedVendor: .antigravity, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
        if session.needsHubBeforeCloud, let snapshot = await antigravityClient.fetchFromRunningHub(now: now) {
            guard RefreshGate.shouldApply(startedVendor: .antigravity, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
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
            guard RefreshGate.shouldApply(startedVendor: .antigravity, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
            antigravitySuccess = snapshot.fetchedAt
            setAntigravity(.ready(snapshot))
            antigravityStore.save(snapshot)
        } catch UsageClientError.unauthorized {
            guard RefreshGate.shouldApply(startedVendor: .antigravity, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
            setAntigravity(.loginExpired)
        } catch {
            guard RefreshGate.shouldApply(startedVendor: .antigravity, currentVendor: vendor, startedGeneration: started, currentGeneration: generation) else { return }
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
