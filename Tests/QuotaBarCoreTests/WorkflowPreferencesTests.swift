import XCTest
@testable import QuotaBarCore

/// 验证工作流偏好持久化、电源与低电量刷新策略、前台应用厂商匹配以及多厂商状态栏槽位元数据。
final class WorkflowPreferencesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testWorkflowSettingsStoreDefaultsAndRoundTrip() {
        let suite = "dev.quotabar.workflow-preferences-tests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = WorkflowSettingsStore(defaults: defaults)

        let initial = store.load()
        XCTAssertEqual(initial, WorkflowSettings())
        XCTAssertEqual(initial.scope, .singleVendor)
        XCTAssertEqual(initial.visualStyle, .monochrome)
        XCTAssertEqual(initial.refreshInterval, .s15)
        XCTAssertEqual(initial.refreshInterval.seconds, 15)
        XCTAssertFalse(initial.autoFollowIDE)
        XCTAssertFalse(initial.statusExportEnabled)

        let custom = WorkflowSettings(
            scope: .allVendors,
            visualStyle: .microBar,
            refreshInterval: .s60,
            autoFollowIDE: true,
            statusExportEnabled: true
        )
        store.save(custom)

        XCTAssertEqual(store.load(), custom)
        XCTAssertEqual(defaults.string(forKey: WorkflowSettingsStore.scopeKey), "allVendors")
        XCTAssertEqual(defaults.string(forKey: WorkflowSettingsStore.visualStyleKey), "microBar")
        XCTAssertEqual(defaults.integer(forKey: WorkflowSettingsStore.refreshIntervalKey), 60)
        XCTAssertTrue(defaults.bool(forKey: WorkflowSettingsStore.autoFollowIDEKey))
        XCTAssertTrue(defaults.bool(forKey: WorkflowSettingsStore.statusExportEnabledKey))

        // 非法值回退到安全默认。
        defaults.set("invalid", forKey: WorkflowSettingsStore.scopeKey)
        defaults.set("invalid", forKey: WorkflowSettingsStore.visualStyleKey)
        defaults.set(999, forKey: WorkflowSettingsStore.refreshIntervalKey)
        let recovered = store.load()
        XCTAssertEqual(recovered.scope, .singleVendor)
        XCTAssertEqual(recovered.visualStyle, .monochrome)
        XCTAssertEqual(recovered.refreshInterval, .s15)
        XCTAssertEqual(RefreshIntervalOption.s300.seconds, 300)
    }

    func testPowerRefreshPolicyPausesOnlyTimerTicks() {
        let active = PowerState()
        let asleep = PowerState(isScreenAsleep: true)
        let locked = PowerState(isSessionLocked: true)
        let lowPowerOnly = PowerState(isLowPowerMode: true)

        XCTAssertFalse(active.isPaused)
        XCTAssertTrue(asleep.isPaused)
        XCTAssertTrue(locked.isPaused)
        XCTAssertFalse(lowPowerOnly.isPaused)

        XCTAssertFalse(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: .timer, power: active))
        XCTAssertFalse(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: .timer, power: lowPowerOnly))
        XCTAssertTrue(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: .timer, power: asleep))
        XCTAssertTrue(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: .timer, power: locked))

        let interactiveReasons: [RefreshReason] = [.launch, .wake, .manual, .vendorChanged, .panelOpened]
        for reason in interactiveReasons {
            XCTAssertFalse(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: reason, power: asleep))
            XCTAssertFalse(PowerRefreshPolicy.shouldSkipBackgroundTick(reason: reason, power: locked))
        }
    }

    func testPowerRefreshPolicyEffectiveIntervalCoversLowPowerAndKeychainPreservation() {
        let normal = PowerState()
        let lowPower = PowerState(isLowPowerMode: true)

        // 正常状态按用户基础频率，低电量翻倍且限制在 [30, 600]。
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.timerInterval, power: normal), 15)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s30, vendorInterval: RefreshPolicy.timerInterval, power: normal), 30)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s60, vendorInterval: RefreshPolicy.timerInterval, power: normal), 60)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s300, vendorInterval: RefreshPolicy.timerInterval, power: normal), 300)

        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.timerInterval, power: lowPower), 30)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s30, vendorInterval: RefreshPolicy.timerInterval, power: lowPower), 60)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s60, vendorInterval: RefreshPolicy.timerInterval, power: lowPower), 120)
        XCTAssertEqual(PowerRefreshPolicy.effectiveInterval(base: .s300, vendorInterval: RefreshPolicy.timerInterval, power: lowPower), 600)

        // 钥匙串等待解密时保留至少 300 秒，避免反复弹窗。
        XCTAssertEqual(
            PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.encryptedLoginInterval, power: normal),
            300
        )
        XCTAssertEqual(
            PowerRefreshPolicy.effectiveInterval(base: .s60, vendorInterval: RefreshPolicy.encryptedLoginInterval, power: normal),
            300
        )
        XCTAssertEqual(
            PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.encryptedLoginInterval, power: lowPower),
            600
        )

        // 登录过期时低电量放宽至 30 秒。
        XCTAssertEqual(
            PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.loginExpiredInterval, power: normal),
            15
        )
        XCTAssertEqual(
            PowerRefreshPolicy.effectiveInterval(base: .s15, vendorInterval: RefreshPolicy.loginExpiredInterval, power: lowPower),
            30
        )
    }

    func testPowerRefreshPolicyVendorsToRefreshRespectsScopeVisibilityAndOrder() {
        let gptReady = GPTDisplay.ready(makeGPTSnapshot(fiveHour: 18, weekly: 40))

        // 单厂商模式只刷新当前厂商。
        XCTAssertEqual(
            PowerRefreshPolicy.vendorsToRefresh(
                activeVendor: .antigravity,
                scope: .singleVendor,
                visibility: MenuBarVisibility(),
                cursor: .signedOut,
                antigravity: .signedOut,
                gpt: gptReady
            ),
            [.antigravity]
        )

        // 多厂商模式以 activeVendor 排首位，默认全包含。
        XCTAssertEqual(
            PowerRefreshPolicy.vendorsToRefresh(
                activeVendor: .antigravity,
                scope: .allVendors,
                visibility: MenuBarVisibility(),
                cursor: .signedOut,
                antigravity: .signedOut,
                gpt: .signedOut
            ),
            [.antigravity, .cursor, .gpt]
        )

        // 非当前厂商全部卡片被隐藏时跳过；GPT 尚未就绪时仍包含以便首次发现。
        var visibility = MenuBarVisibility()
        visibility.setVisible(false, for: .cursorModels)
        visibility.setVisible(false, for: .otherModels)
        visibility.setVisible(false, for: .grokBot)
        XCTAssertEqual(
            PowerRefreshPolicy.vendorsToRefresh(
                activeVendor: .antigravity,
                scope: .allVendors,
                visibility: visibility,
                cursor: .ready(makeCursorSnapshot(cm: 10, om: 20)),
                antigravity: .signedOut,
                gpt: .signedOut
            ),
            [.antigravity, .gpt]
        )

        // GPT 已就绪且所有已知窗口都隐藏时跳过。
        visibility.setVisible(false, for: "gpt:5H:5 小时")
        visibility.setVisible(false, for: "gpt:WK:每周")
        XCTAssertEqual(
            PowerRefreshPolicy.vendorsToRefresh(
                activeVendor: .antigravity,
                scope: .allVendors,
                visibility: visibility,
                cursor: .ready(makeCursorSnapshot(cm: 10, om: 20)),
                antigravity: .signedOut,
                gpt: gptReady
            ),
            [.antigravity]
        )
    }

    func testActiveAppVendorMatcherMatchesExpectedAppsAndIgnoresUnknownAndSelf() {
        // Cursor
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.todesktop.230313mzl4w4u92"), .cursor)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "COM.TODESKTOP.230313MZL4W4U92"), .cursor)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.cursor.Cursor"), .cursor)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.anysphere.cursor"), .cursor)

        // Antigravity Desktop & IDE
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.google.antigravity"), .antigravity)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.google.Antigravity.IDE"), .antigravity)

        // GPT / Terminals
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.apple.Terminal"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.googlecode.iterm2"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.mitchellh.ghostty"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "dev.warp.Warp-Stable"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "org.alacritty"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "net.kovidgoyal.kitty"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.github.wez.wezterm"), .gpt)
        XCTAssertEqual(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.openai.chat"), .gpt)

        // Unknown / browser / Finder / QuotaBar self
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: nil))
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: ""))
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "dev.quotabar.mac"))
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.apple.finder"))
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.google.Chrome"))
        XCTAssertNil(ActiveAppVendorMatcher.vendor(forBundleIdentifier: "com.apple.Safari"))
    }

    func testMultiVendorSlotBuilderSingleVendorEnrichesMetadataAndSeverity() {
        let cursor = UsageDisplay.ready(makeCursorSnapshot(
            cm: 40,
            om: 85,
            grok: GrokBotUsage(allowance: .included, percent: 99.6, resetAt: now.addingTimeInterval(2 * 3600)),
            cursorStale: true,
            grokStale: false
        ))

        let usedSlots = MultiVendorSlotBuilder.slots(
            activeVendor: .cursor,
            scope: .singleVendor,
            cursor: cursor,
            antigravity: .signedOut,
            gpt: .signedOut,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(usedSlots.count, 3)
        XCTAssertEqual(usedSlots[0].vendor, .cursor)
        XCTAssertEqual(usedSlots[0].usedPercent, 40)
        XCTAssertEqual(usedSlots[0].fillFraction ?? -1, 0.4, accuracy: 0.0001)
        XCTAssertEqual(usedSlots[0].severity, .normal)
        XCTAssertTrue(usedSlots[0].isStale)
        XCTAssertFalse(usedSlots[0].isExhaustedCountdown)

        XCTAssertEqual(usedSlots[1].severity, .warning)
        XCTAssertTrue(usedSlots[1].isStale)

        XCTAssertEqual(usedSlots[2].severity, .exhausted)
        XCTAssertFalse(usedSlots[2].isStale)
        XCTAssertTrue(usedSlots[2].isExhaustedCountdown)
        XCTAssertEqual(usedSlots[2].slot.label.percentText, "2h")

        let remainingSlots = MultiVendorSlotBuilder.slots(
            activeVendor: .cursor,
            scope: .singleVendor,
            cursor: cursor,
            antigravity: .signedOut,
            gpt: .signedOut,
            visibility: MenuBarVisibility(),
            mode: .remaining,
            now: now
        )
        XCTAssertEqual(remainingSlots[0].fillFraction ?? -1, 0.6, accuracy: 0.0001)
        XCTAssertEqual(remainingSlots[1].fillFraction ?? -1, 0.15, accuracy: 0.0001)
        XCTAssertEqual(remainingSlots[1].severity, .warning)
    }

    func testMultiVendorSlotBuilderAllVendorsUnionFiltersSignedOutAndFallback() {
        let cursor = UsageDisplay.ready(makeCursorSnapshot(cm: 14, om: 42.1))
        let ag = AntigravityDisplay.ready(makeAntigravitySnapshot(gm: 14, cgm: 96))
        let gptNoticeOnly = GPTDisplay.ready(GPTSnapshot(
            providerID: "relay",
            providerName: "Relay",
            windows: [],
            creditsText: nil,
            notice: .usageQueryDisabled,
            fetchedAt: now,
            stale: false
        ))

        // 只合并就绪厂商，跳过未登录或仅提示的 GPT。
        let union = MultiVendorSlotBuilder.slots(
            activeVendor: .gpt,
            scope: .allVendors,
            cursor: cursor,
            antigravity: ag,
            gpt: gptNoticeOnly,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(
            union.map(\.slot.kind),
            [.meter(.cursorModels), .meter(.otherModels), .meter(.grokBot), .meter(.geminiModels), .meter(.claudeGPTModels)]
        )
        XCTAssertEqual(union.map(\.vendor), [.cursor, .cursor, .cursor, .antigravity, .antigravity])
        XCTAssertEqual(union.last?.severity, .critical)

        // 单个厂商全隐藏时不混入 fallback，只展示剩余厂商。
        var visibility = MenuBarVisibility()
        visibility.setVisible(false, for: .cursorModels)
        visibility.setVisible(false, for: .otherModels)
        visibility.setVisible(false, for: .grokBot)
        let partial = MultiVendorSlotBuilder.slots(
            activeVendor: .cursor,
            scope: .allVendors,
            cursor: cursor,
            antigravity: ag,
            gpt: .signedOut,
            visibility: visibility,
            mode: .used,
            now: now
        )
        XCTAssertEqual(partial.map(\.slot.kind), [.meter(.geminiModels), .meter(.claudeGPTModels)])

        // 所有已就绪厂商的卡片都被隐藏时，只返回单一 fallback 槽位。
        visibility.setVisible(false, for: .geminiModels)
        visibility.setVisible(false, for: .claudeGPTModels)
        let allHidden = MultiVendorSlotBuilder.slots(
            activeVendor: .cursor,
            scope: .allVendors,
            cursor: cursor,
            antigravity: ag,
            gpt: .signedOut,
            visibility: visibility,
            mode: .used,
            now: now
        )
        XCTAssertEqual(allHidden.count, 1)
        XCTAssertEqual(allHidden.first?.slot.kind, .hiddenFallback)
        XCTAssertNil(allHidden.first?.vendor)

        // 没有任何厂商就绪时回退到当前厂商占位，菜单栏不留白。
        let noneReady = MultiVendorSlotBuilder.slots(
            activeVendor: .antigravity,
            scope: .allVendors,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: .signedOut,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(noneReady.map(\.slot.kind), [.meter(.geminiModels), .meter(.claudeGPTModels)])
        XCTAssertEqual(noneReady.map(\.vendor), [.antigravity, .antigravity])
    }

    func testSeverityThresholdsAndVendorSummaryFormatting() {
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: nil), .normal)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 79.9), .normal)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 80.0), .warning)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 94.9), .warning)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 95.0), .critical)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 99.49), .critical)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 99.5), .exhausted)
        XCTAssertEqual(MultiVendorSlotBuilder.severity(usedPercent: 15.0, isExhaustedCountdown: true), .exhausted)

        let cursor = UsageDisplay.ready(makeCursorSnapshot(cm: 14, om: 42.1))
        let ag = AntigravityDisplay.ready(makeAntigravitySnapshot(
            gm: 14,
            cgm: 100,
            cgmResetAt: now.addingTimeInterval(2 * 3600 + 15 * 60)
        ))
        let gpt = GPTDisplay.ready(makeGPTSnapshot(fiveHour: 18, weekly: 40))

        XCTAssertEqual(
            MultiVendorSlotBuilder.vendorSummary(vendor: .cursor, cursor: cursor, antigravity: ag, gpt: gpt, mode: .used, now: now),
            "CM 14.0% · OM 42.1%"
        )
        XCTAssertEqual(
            MultiVendorSlotBuilder.vendorSummary(vendor: .antigravity, cursor: cursor, antigravity: ag, gpt: gpt, mode: .used, now: now),
            "GM 14.0% · CGM 2h15m"
        )
        XCTAssertEqual(
            MultiVendorSlotBuilder.vendorSummary(vendor: .gpt, cursor: cursor, antigravity: ag, gpt: gpt, mode: .used, now: now),
            "5H 18.0% · WK 40.0%"
        )
        XCTAssertEqual(
            MultiVendorSlotBuilder.vendorSummary(vendor: .gpt, cursor: cursor, antigravity: ag, gpt: gpt, mode: .remaining, now: now),
            "5H 82.0% · WK 60.0%"
        )
        XCTAssertNil(
            MultiVendorSlotBuilder.vendorSummary(vendor: .cursor, cursor: .signedOut, antigravity: ag, gpt: gpt, mode: .used, now: now)
        )
        XCTAssertNil(
            MultiVendorSlotBuilder.vendorSummary(vendor: .antigravity, cursor: cursor, antigravity: .loginExpired, gpt: gpt, mode: .used, now: now)
        )
        XCTAssertNil(
            MultiVendorSlotBuilder.vendorSummary(vendor: .gpt, cursor: cursor, antigravity: ag, gpt: .unavailable, mode: .used, now: now)
        )
    }

    func testMultiVendorSlotBuilderMarksWeeklyBlockedGPTAndBalanceWindows() {
        let gptBlocked = GPTDisplay.ready(GPTSnapshot(
            providerID: "official",
            providerName: "ChatGPT",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: 15, remainingText: "85%", usedText: "15%", resetAt: now.addingTimeInterval(3600)),
                GPTWindow(code: "WK", title: "每周", usedPercent: 100, remainingText: "0%", usedText: "100%", resetAt: now.addingTimeInterval(48 * 3600)),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: true
        ))
        let blockedSlots = MultiVendorSlotBuilder.slots(
            activeVendor: .gpt,
            scope: .singleVendor,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: gptBlocked,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertEqual(blockedSlots.count, 2)
        XCTAssertTrue(blockedSlots[0].isExhaustedCountdown)
        XCTAssertEqual(blockedSlots[0].severity, .exhausted)
        XCTAssertTrue(blockedSlots[0].isStale)
        XCTAssertEqual(blockedSlots[0].slot.label.percentText, "2d")

        let balanceOnly = GPTDisplay.ready(GPTSnapshot(
            providerID: "relay",
            providerName: "Relay",
            windows: [
                GPTWindow(code: "BAL", title: "余额", usedPercent: nil, remainingText: "12.35 CNY", usedText: nil, resetAt: nil),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        ))
        let balanceSlots = MultiVendorSlotBuilder.slots(
            activeVendor: .gpt,
            scope: .singleVendor,
            cursor: .signedOut,
            antigravity: .signedOut,
            gpt: balanceOnly,
            visibility: MenuBarVisibility(),
            mode: .used,
            now: now
        )
        XCTAssertNil(balanceSlots[0].usedPercent)
        XCTAssertNil(balanceSlots[0].fillFraction)
        XCTAssertEqual(balanceSlots[0].severity, .normal)
    }

    private func makeCursorSnapshot(
        cm: Double?,
        om: Double?,
        grok: GrokBotUsage = .unknown,
        cursorStale: Bool = false,
        grokStale: Bool = false
    ) -> UsageSnapshot {
        UsageSnapshot(
            cursorModels: ModelPool(percent: cm, periodTokens: nil, todayTokens: nil, models: []),
            otherModels: ModelPool(percent: om, periodTokens: nil, todayTokens: nil, models: []),
            grokBot: grok,
            fetchedAt: now,
            cursorStale: cursorStale,
            grokStale: grokStale
        )
    }

    private func makeAntigravitySnapshot(
        gm: Double?,
        cgm: Double?,
        cgmResetAt: Date? = nil
    ) -> AntigravitySnapshot {
        AntigravitySnapshot(
            boards: AntigravityBoards(
                gemini: AntigravityPool(usedPercent: gm, fiveHour: nil, weekly: nil, models: []),
                other: AntigravityPool(
                    usedPercent: cgm,
                    fiveHour: cgmResetAt.map { QuotaWindow(remainingFraction: 0, remainingAmount: nil, resetAt: $0) },
                    weekly: nil,
                    models: []
                )
            ),
            fetchedAt: now,
            stale: false,
            loginSource: .desktop
        )
    }

    private func makeGPTSnapshot(fiveHour: Double?, weekly: Double?) -> GPTSnapshot {
        GPTSnapshot(
            providerID: "official",
            providerName: "ChatGPT",
            windows: [
                GPTWindow(code: "5H", title: "5 小时", usedPercent: fiveHour, remainingText: nil, usedText: nil, resetAt: nil),
                GPTWindow(code: "WK", title: "每周", usedPercent: weekly, remainingText: nil, usedText: nil, resetAt: nil),
            ],
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        )
    }
}
