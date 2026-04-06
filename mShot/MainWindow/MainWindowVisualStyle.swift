//
//  MainWindowVisualStyle.swift
//  mShot
//
//  主窗口视觉样式定义
//  集中管理所有 UI 颜色、尺寸、圆角等视觉常量
//  当前使用深色专业工具主题
//

import SwiftUI

// MARK: - 状态消息音调

/// 状态消息的语义类型
/// 用于确定状态消息的颜色方案（成功/错误/信息）
enum StatusMessageTone: Equatable {
    case success  // 成功 - 绿色主题
    case error    // 错误 - 红色主题
    case info     // 信息 - 蓝色主题
}

// MARK: - 状态消息样式解析器

/// 根据消息内容自动判断状态类型
/// 通过关键词匹配识别消息语义
enum StatusMessageStyleResolver {

    /// 根据消息文本判断音调
    ///
    /// 匹配规则：
    /// - 错误：包含"失败"、"错误"、"无法"、"未授权"、"需要"
    /// - 成功：包含"成功"、"已保存"、"已复制"
    /// - 其他：默认信息类型
    ///
    /// - Parameter message: 状态消息文本
    /// - Returns: 对应的音调类型，如果消息为空则返回 nil
    static func tone(for message: String?) -> StatusMessageTone? {
        guard let raw = message?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        // 错误关键词检测
        if raw.contains("失败") || raw.contains("错误") || raw.contains("无法") || raw.contains("未授权") || raw.contains("需要") {
            return .error
        }

        // 成功关键词检测
        if raw.contains("成功") || raw.contains("已保存") || raw.contains("已复制") {
            return .success
        }

        // 默认信息类型
        return .info
    }
}

// MARK: - 视觉样式枚举

/// 主窗口视觉样式集中管理
/// 定义深色专业工具主题的所有视觉常量
enum MainWindowVisualStyle {

    // MARK: - 深色主题颜色

    /// 窗口背景色 - 深灰
    /// 用于主窗口的整体背景
    static let windowBackground = Color(red: 0.118, green: 0.118, blue: 0.118) // #1E1E1E

    /// 卡片背景色 - 中灰
    /// 用于内容卡片、区域块
    static let cardBackground = Color(red: 0.176, green: 0.176, blue: 0.176) // #2D2D2D

    /// 卡片边框色 - 浅灰
    /// 用于卡片分割和层次区分
    static let cardBorder = Color(red: 0.239, green: 0.239, blue: 0.239) // #3D3D3D

    /// 强调色 - 琥珀色
    /// 用于主要按钮、交互元素
    static let accentAmber = Color(red: 0.953, green: 0.612, blue: 0.071) // #F39C12

    /// 主要文字颜色 - 白色
    static let textPrimary = Color.white

    /// 次要文字颜色 - 灰色
    /// 用于标签、提示文字
    static let textSecondary = Color(red: 0.533, green: 0.533, blue: 0.533) // #888888

    // MARK: - 尺寸常量

    /// 页面内边距
    /// 窗口内容与边缘的距离
    static let pagePadding: CGFloat = 24

    /// 卡片圆角半径
    static let cardCornerRadius: CGFloat = 12

    /// 控件圆角半径
    /// ���钮、输入框等小型控件
    static let controlCornerRadius: CGFloat = 9

    /// 区块间距
    /// 页面内各区块之间的垂直间距
    static let sectionSpacing: CGFloat = 12

    // MARK: - 向后兼容别名

    /// 旧版渐变顶部颜色（别名）
    static let windowTop = windowBackground
    /// 旧版渐变底部颜色（别名）
    static let windowBottom = windowBackground
    /// 旧版蓝色强调色（别名）
    static let accentBlue = accentAmber

    // MARK: - 状态消息颜色

    /// 获取状态消息背景色
    /// 根据音调返回深色背景
    ///
    /// - Parameter tone: 状态音调
    /// - Returns: 对应的背景颜色
    static func statusBackground(for tone: StatusMessageTone) -> Color {
        switch tone {
        case .success:
            return Color(red: 0.118, green: 0.227, blue: 0.165) // #1E3A2A
        case .error:
            return Color(red: 0.227, green: 0.118, blue: 0.118) // #3A1E1E
        case .info:
            return Color(red: 0.118, green: 0.165, blue: 0.227) // #1E2A3A
        }
    }

    /// 获取状态消息前景色（文字色）
    ///
    /// - Parameter tone: 状态音调
    /// - Returns: 对应的文字颜色
    static func statusForeground(for tone: StatusMessageTone) -> Color {
        switch tone {
        case .success:
            return Color(red: 0.153, green: 0.682, blue: 0.376) // #27AE60
        case .error:
            return Color(red: 0.906, green: 0.298, blue: 0.235) // #E74C3C
        case .info:
            return Color(red: 0.204, green: 0.596, blue: 0.859) // #3498DB
        }
    }
}

// MARK: - 视图修饰器

/// 深色卡片修饰器
/// 为视图添加深色背景和边框
struct DarkCardModifier: ViewModifier {

    /// 修饰器主体
    /// 应用背景色和边框
    func body(content: Content) -> some View {
        content
            .background(MainWindowVisualStyle.cardBackground)
            .overlay(
                RoundedRectangle(
                    cornerRadius: MainWindowVisualStyle.cardCornerRadius,
                    style: .continuous
                )
                .stroke(MainWindowVisualStyle.cardBorder, lineWidth: 1)
            )
    }
}

// MARK: - View 扩展

extension View {

    /// 应用深色卡片样式
    ///
    /// - Returns: 修饰后的视图
    func darkCard() -> some View {
        modifier(DarkCardModifier())
    }

    /// 旧版玻璃卡片样式（别名）
    /// 保持向后兼容
    func glassCard() -> some View {
        darkCard()
    }
}