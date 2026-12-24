import AppKit
import SwiftUI

/**
 * 模块：自适应低饱和色板
 * 职责：为浅色与深色模式提供低眩光、对比度均衡的语义色、进度条渐变端点与模型分布色。
 * 边界：纯颜色定义，不持有界面状态，不直接布局视图。
 */
enum QuotaPalette {
    static let usedBlue = adaptive(light: (0.26, 0.56, 0.83), dark: (0.36, 0.65, 0.89))
    static let remainingGreen = adaptive(light: (0.20, 0.65, 0.50), dark: (0.30, 0.72, 0.58))
    static let warningAmber = adaptive(light: (0.82, 0.58, 0.22), dark: (0.87, 0.68, 0.33))
    static let criticalRed = adaptive(light: (0.83, 0.38, 0.39), dark: (0.87, 0.49, 0.49))

    static let onlineDot = adaptive(light: (0.21, 0.66, 0.51), dark: (0.30, 0.73, 0.59))
    static let staleDot = adaptive(light: (0.84, 0.59, 0.24), dark: (0.87, 0.68, 0.34))
    static let offlineDot = adaptive(light: (0.84, 0.39, 0.39), dark: (0.87, 0.50, 0.49))

    static let usedBar: [Color] = [
        adaptive(light: (0.28, 0.57, 0.84), dark: (0.34, 0.61, 0.87)),
        adaptive(light: (0.35, 0.63, 0.86), dark: (0.41, 0.67, 0.89)),
    ]

    static let remainingBar: [Color] = [
        adaptive(light: (0.22, 0.65, 0.51), dark: (0.28, 0.69, 0.55)),
        adaptive(light: (0.29, 0.70, 0.56), dark: (0.35, 0.74, 0.60)),
    ]

    static let warningBar: [Color] = [
        adaptive(light: (0.85, 0.65, 0.27), dark: (0.87, 0.69, 0.35)),
        adaptive(light: (0.83, 0.56, 0.23), dark: (0.85, 0.61, 0.29)),
    ]

    static let criticalBar: [Color] = [
        adaptive(light: (0.85, 0.45, 0.38), dark: (0.87, 0.51, 0.44)),
        adaptive(light: (0.83, 0.37, 0.39), dark: (0.85, 0.45, 0.46)),
    ]

    static let models: [Color] = [
        adaptive(light: (0.29, 0.57, 0.84), dark: (0.39, 0.66, 0.88)),
        adaptive(light: (0.23, 0.66, 0.53), dark: (0.33, 0.72, 0.60)),
        adaptive(light: (0.56, 0.50, 0.84), dark: (0.65, 0.60, 0.88)),
        adaptive(light: (0.83, 0.58, 0.27), dark: (0.86, 0.66, 0.36)),
        adaptive(light: (0.82, 0.46, 0.59), dark: (0.86, 0.55, 0.66)),
        adaptive(light: (0.27, 0.65, 0.71), dark: (0.37, 0.72, 0.77)),
    ]

    private static func adaptive(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
    }
}
