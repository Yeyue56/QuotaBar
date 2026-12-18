import QuotaBarCore
import SwiftUI

/**
 * 模块：语言选项列表
 * 职责：按控制台卡片的圆角和描边排列四种语言。
 * 边界：不决定按钮位置，不保存选择。
 */
struct LanguageChoiceList: View {
    var language: AppLanguage
    var select: @MainActor (AppLanguage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(AppLanguage.allCases, id: \.self) { item in
                LanguageChoiceRow(item: item, isSelected: item == language) {
                    select(item)
                }
            }
        }
        .padding(6)
        .frame(width: 164)
        .background(card)
        .overlay(cardStroke)
        .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
        .padding(18)
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(nsColor: .windowBackgroundColor))
    }

    private var cardStroke: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
    }
}
