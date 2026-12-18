import QuotaBarCore
import SwiftUI

/**
 * 模块：语言选项
 * 职责：显示一种语言的名称，并标出当前选中项。
 * 边界：不保存选择，不计算列表位置。
 */
struct LanguageChoiceRow: View {
    var item: AppLanguage
    var isSelected: Bool
    var select: @MainActor () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                Text(item.nativeName)
                    .font(.callout)
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }

    private var rowFill: Color {
        if isSelected { return Color.primary.opacity(0.08) }
        if hovered { return Color.primary.opacity(0.05) }
        return .clear
    }
}
