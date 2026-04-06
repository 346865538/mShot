//
//  CaptureDisplaySections.swift
//  mShot
//
//  截图显示区块管理
//  根据应用状态动态生成显示区块列表
//

import Foundation

// MARK: - 显示区块结构

/// 单一显示区块
/// 表示主窗口中一个可显示的内容区域
struct CaptureDisplaySection: Equatable, Identifiable {

    /// 区块类型
    /// 决定显示样式和图标
    enum Kind: Equatable {
        case warning      // 警告提示
        case message      // 一般消息
        case ocr          // OCR 识别结果
        case translation  // 翻译结果
        case color        // 取色结果
        case placeholder  // 空占位符
    }

    /// 强调程度
    /// 控制显示优先级和视觉权重
    enum Emphasis: Equatable {
        case normal  // 正常强调
        case high    // 高强调（突出显示）
    }

    // MARK: - 属性

    /// 区块类型
    let kind: Kind

    /// 标题（可选）
    let title: String?

    /// 正文内容
    let body: String

    /// 强调程度
    let emphasis: Emphasis

    // MARK: - 唯一标识符

    /// 用于 SwiftUI ForEach 渲染的唯一 ID
    var id: String {
        "\(kind)-\(title ?? "")-\(body)"
    }
}

// MARK: - 区块组合器

/// 区块组合工具
/// 根据各种输入状态动态生成显示区块列表
enum CaptureDisplaySections {

    /// 组合显示区块
    /// 根据应用当前状态生成需要显示的区块列表
    /// 区块按优先级排序：权限警告 > 用户消息 > OCR > 翻译 > 取色
    ///
    /// 生成规则：
    /// 1. 无 Downloads 权限时显示权限警告
    /// 2. 有用户消息时显示消息区块
    /// 3. 有 OCR 结果时显示 OCR 区块
    /// 4. 有翻译结果时显示翻译区块
    /// 5. 有取色结果时显示取色区块（高强调）
    /// 6. 没有任何内容时显示占位符
    ///
    /// - Parameters:
    ///   - hasDownloadsAccess: Downloads 目录访问权限状态
    ///   - userMessage: 用户状态消息
    ///   - ocrText: OCR 识别文本
    ///   - translationText: 翻译结果文本
    ///   - colorText: 取色结果（颜色值）
    /// - Returns: 按优先级排序的区块数组
    static func compose(
        hasDownloadsAccess: Bool,
        userMessage: String?,
        ocrText: String?,
        translationText: String?,
        colorText: String?
    ) -> [CaptureDisplaySection] {
        var output: [CaptureDisplaySection] = []

        // 权限警告（最高优先级）
        if !hasDownloadsAccess {
            output.append(.init(
                kind: .warning,
                title: "权限提醒",
                body: "未授权访问 Downloads，截图可能无法保存到下载目录",
                emphasis: .normal
            ))
        }

        // 用户消息
        if let userMessage = trimmed(userMessage) {
            output.append(.init(kind: .message, title: "状态", body: userMessage, emphasis: .normal))
        }

        // OCR 结果
        if let ocrText = trimmed(ocrText) {
            output.append(.init(kind: .ocr, title: "OCR", body: ocrText, emphasis: .normal))
        }

        // 翻译结果
        if let translationText = trimmed(translationText) {
            output.append(.init(kind: .translation, title: "翻译结果", body: translationText, emphasis: .normal))
        }

        // 取色结果（高强调）
        if let colorText = trimmed(colorText) {
            output.append(.init(kind: .color, title: "取色结果", body: colorText, emphasis: .high))
        }

        // 空占位符
        if output.isEmpty {
            output.append(.init(kind: .placeholder, title: nil, body: "暂无内容", emphasis: .normal))
        }

        return output
    }

    /// 辅助方法：去除文本首尾空白
    ///
    /// - Parameter text: 输入文本
    /// - Returns: 去除空白后的文本，如果为空则返回 nil
    private static func trimmed(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else {
            return nil
        }
        return t
    }
}