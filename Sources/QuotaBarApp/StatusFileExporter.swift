import Foundation
import QuotaBarCore

/**
 * 模块：脱敏状态文件写入器
 * 职责：将 Core 构建的无凭据 StatusExportPayload 以原子写入方式落地到本地 JSON 文件，供 tmux 或终端提示符读取。
 * 边界：只负责目录创建与原子落盘，不构造业务快照，失败时静默忽略且不输出日志。
 */
enum StatusFileExporter {
    static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".cache/quotabar/status.json", isDirectory: false)
    }

    static func write(payload: StatusExportPayload, to url: URL = defaultURL) {
        let directory = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: nil
            )
            let data = try StatusExporter.encodeJSON(payload)
            try data.write(to: url, options: .atomic)
        } catch {
            // 状态导出为可选辅助能力，写入失败时静默忽略。
        }
    }
}
