import QuotaBarCore
import SwiftUI

/**
 * 模块：全部隐藏时的状态栏兜底悬窗
 * 职责：说明当前厂商的状态栏用量项已全部关闭，并提供打开控制台的快捷入口。
 * 边界：不修改开关状态，不发起刷新请求。
 */
struct HiddenMenuBarHoverView: View {
    var body: some View {
        HoverEmptyCard(
            symbol: "menubar.rectangle",
            title: L10n.text(.allHiddenTitle),
            message: L10n.text(.allHiddenMessage),
            tint: QuotaPalette.usedBlue
        )
        .padding(14)
        .frame(width: 284, alignment: .leading)
    }
}
