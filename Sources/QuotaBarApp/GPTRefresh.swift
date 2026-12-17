import Foundation
import QuotaBarCore

/**
 * 模块：GPT 刷新
 * 职责：按当前 CC Switch 供应商更新 GPT 显示，并丢掉换供应商之前的数字。
 * 边界：不解析响应，不写回令牌。Cursor 与 Antigravity 的刷新不经过这里。
 */
extension AppModel {
    func refreshGPT(_ reason: RefreshReason) async {
        let started = generation
        let now = Date()
        let shownID: String? = {
            if case .ready(let snapshot) = gpt { return snapshot.providerID }
            return nil
        }()
        let providerChanged = gptClient.reader.read().providerID != shownID
        guard providerChanged || RefreshPolicy.shouldRefresh(lastSuccess: gptSuccess, now: now, reason: reason) else { return }
        let result = await gptClient.fetch(now: now)
        guard RefreshGate.shouldApply(
            startedVendor: .gpt,
            currentVendor: vendor,
            startedGeneration: started,
            currentGeneration: generation
        ) else { return }
        let next = GPTDisplayUpdate.applying(previous: gpt, result: result)
        if case .ready(let snapshot) = next {
            if snapshot.notice == nil {
                gptSuccess = snapshot.fetchedAt
            }
            gptStore.save(snapshot)
        }
        setGPT(next)
    }
}
