import Foundation

/**
 * 模块：悬窗时钟
 * 职责：悬窗打开时每秒推进当前时间，让“刚刚更新”和重置倒计时继续走。
 * 边界：不发起用量请求。悬窗关闭后停止。
 */
@MainActor
@Observable
final class HoverClock {
    var now = Date()
    private var ticking = false
    private var generation = 0

    func start() {
        guard !ticking else { return }
        ticking = true
        generation += 1
        schedule(generation)
    }

    func stop() {
        ticking = false
        generation += 1
    }

    private func schedule(_ token: Int) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard ticking, token == generation else { return }
            now = Date()
            schedule(token)
        }
    }
}
