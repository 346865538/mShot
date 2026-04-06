//
//  ClipboardService.swift
//  mShot
//
//  剪贴板服务协议及默认实现
//  封装系统剪贴板操作，支持图像和文本复制
//

import AppKit

// MARK: - 服务协议

/// 剪贴板服务协议
/// 定义将内容复制到系统剪贴板的能力
protocol ClipboardService {

    /// 复制图像到剪贴板
    ///
    /// - Parameter image: 要复制的 NSImage
    /// - Returns: 是否复制成功
    func copy(_ image: NSImage) -> Bool

    /// 复制文本到剪贴板
    ///
    /// - Parameter text: 要复制的文本
    /// - Returns: 是否复制成功
    func copyText(_ text: String) -> Bool
}

// MARK: - 默认实现

/// 剪贴板服务默认实现
/// 使用 NSPasteboard 进行剪贴板操作
struct DefaultClipboardService: ClipboardService {

    // MARK: - ClipboardService 协议实现

    /// 复制图像到剪贴板
    ///
    /// 实现逻辑：
    /// 1. 获取系统通用剪贴板（NSPasteboard.general）
    /// 2. 清空现有内容
    /// 3. 写入图像对象
    ///
    /// - Parameter image: 要复制的图像
    /// - Returns: 操作结果
    func copy(_ image: NSImage) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.writeObjects([image])
    }

    /// 复制文本到剪贴板
    ///
    /// 实现逻辑：
    /// 1. 获取系统通用剪贴板
    /// 2. 清空现有内容
    /// 3. 设置字符串内容，使用 .string 类型
    ///
    /// - Parameter text: 要复制的文本
    /// - Returns: 操作结果
    func copyText(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}