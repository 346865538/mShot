//
//  FileAccessService.swift
//  mShot
//
//  文件访问服务协议及默认实现
//  管理对用户 Downloads 目录的安全访问（Security-Scoped Access）
//

import Foundation
import AppKit

// MARK: - 错误类型

/// 文件访问操作可能发生的错误
enum FileAccessError: Error {

    /// 创建书签失败
    /// 无法为目录创建持久化书签
    case bookmarkCreationFailed

    /// 解析书签失败
    /// 无法解析已保存的书签数据
    case bookmarkResolutionFailed

    /// 无效的目录
    /// 指定的目录不存在或不可访问
    case invalidDirectory

    /// 安全范围访问失败
    /// 无法获得 Security-Scoped 访问权限
    case securityScopeAccessFailed
}

// MARK: - 服务协议

/// 文件访问服务协议（必须在主线程调用）
/// 封装 macOS Security-Scoped Access 功能
/// 用于在沙盒环境中访问用户授权的目录
@MainActor
protocol FileAccessService {

    /// 检查是否有 Downloads 目录访问权限
    ///
    /// - Returns: 是否已获得授权
    func hasDownloadsAccess() -> Bool

    /// 请求用户授权访问 Downloads 目录
    /// 显示系统文件选择面板让用户选择目录
    ///
    /// - Returns: 授权是否成功
    func requestDownloadsAccess() async -> Bool

    /// 获取 Downloads 目录 URL
    /// 需要先通过 requestDownloadsAccess 获得授权
    ///
    /// - Returns: Downloads 目录 URL，如果未授权则返回 nil
    func getDownloadsDirectory() -> URL?

    /// 在安全范围内执行文件操作
    /// 自动管理资源的获取和释放
    ///
    /// - Parameter action: 要执行的操作，接收目录 URL
    /// - Returns: 操作返回值
    /// - Throws: FileAccessError
    func accessDownloads<T>(_ action: (URL) throws -> T) throws -> T
}

// MARK: - 默认实现

/// 文件访问服务默认实现
/// 使用 Security-Scoped Bookmarks 实现持久化目录访问
/// 工作原理：
/// 1. 用户首次授权时，创建书签数据并存储
/// 2. 再次启动时，解析书签恢复访问权限
/// 3. 使用 startAccessingSecurityScopedResource() 获取临时访问权限
/// 4. 操作完成后使用 stopAccessingSecurityScopedResource() 释放权限
@MainActor
struct DefaultFileAccessService: FileAccessService {

    // MARK: - 常量

    /// UserDefaults 中存储书签的键名
    private let bookmarkKey = "downloadsDirectoryBookmark"

    // MARK: - FileAccessService 协议实现

    /// 检查 Downloads 目录访问权限
    ///
    /// 实现逻辑：
    /// 1. 尝试解析已保存的书签
    /// 2. 使用 startAccessingSecurityScopedResource 测试访问
    /// 3. 立即释放访问权限
    ///
    /// - Returns: 权限状态
    func hasDownloadsAccess() -> Bool {
        NSLog("[DevDebug] 文件访问: hasDownloadsAccess() 被调用")
        guard let url = resolveDownloadsURL() else {
            return false
        }

        let accessing = url.startAccessingSecurityScopedResource()
        NSLog("[DevDebug] 文件访问: hasDownloadsAccess() ��全范围访问状态: \(accessing), URL: \(url.path)")
        if accessing {
            url.stopAccessingSecurityScopedResource()
        }
        return accessing
    }

    /// 请求用户授权访问 Downloads 目录
    ///
    /// 实现逻辑：
    /// 1. 显示 NSOpenPanel 引导用户选择 Downloads 目录
    /// 2. 验证用户选择的确实是 Downloads 目录（安全检查）
    /// 3. 创建 Security-Scoped Bookmark 并保存
    /// 4. 验证书签可以正常解析
    ///
    /// - Returns: 授权结果
    func requestDownloadsAccess() async -> Bool {
        let expectedURL = expectedDownloadsURL()

        // 创建文件选择面板
        let panel = NSOpenPanel()
        panel.message = "请选择 Downloads 文件夹以保存截图"
        panel.prompt = "授权访问"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = expectedURL

        // 异步等待用户选择
        let result = await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                panel.begin { result in
                    continuation.resume(returning: result)
                }
            }
        }

        guard result == .OK, let selectedURL = panel.url else {
            return false
        }

        // 安全检查：验证用户选择的是正确的目录
        let selectedPath = normalizedPath(for: selectedURL)
        let expectedPath = normalizedPath(for: expectedURL)
        guard selectedPath == expectedPath else {
            NSLog("[DevDebug] 文件访问: 选择的目录不匹配, selected=\(selectedPath), expected=\(expectedPath)")
            return false
        }

        // 创建并保存 Security-Scoped Bookmark
        do {
            let bookmarkData = try selectedURL.bookmarkData(options: .withSecurityScope)

            // 验证书签可以正常解析
            var isStale = false
            let resolvedURL = try URL(
                resolvingBookmarkData: bookmarkData,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            guard !isStale else {
                NSLog("[DevDebug] 文件访问: 新创建的 bookmark 已过期")
                return false
            }

            guard normalizedPath(for: resolvedURL) == expectedPath else {
                NSLog("[DevDebug] 文件访问: bookmark 解析后的目录不匹配, resolved=\(resolvedURL.path), expected=\(expectedPath)")
                return false
            }

            // 验证访问权限
            let accessing = resolvedURL.startAccessingSecurityScopedResource()
            NSLog("[DevDebug] 文件访问: requestDownloadsAccess() 安全范围访问状态: \(accessing), URL: \(resolvedURL.path)")
            guard accessing else {
                return false
            }
            resolvedURL.stopAccessingSecurityScopedResource()

            // 持久化保存书签
            UserDefaults.standard.set(bookmarkData, forKey: bookmarkKey)
            NSLog("[DevDebug] 文件访问: bookmark 创建成功")
            return true
        } catch {
            NSLog("[DevDebug] 文件访问: 创建或验证 bookmark 失败, error=\(error)")
            return false
        }
    }

    /// 获取 Downloads 目录 URL
    ///
    /// - Returns: 目录 URL 或 nil
    func getDownloadsDirectory() -> URL? {
        guard let url = resolveDownloadsURL() else {
            return nil
        }

        NSLog("[DevDebug] 文件访问: getDownloadsDirectory 返回: \(url.path)")
        return url
    }

    /// 在安全范围内执行文件操作
    ///
    /// 实现逻辑：
    /// 1. 解析书签获取目录 URL
    /// 2. 启动安全范围访问
    /// 3. 执行用户操作
    /// 4. 在 defer 中确保释放访问权限
    ///
    /// - Parameter action: 文件操作
    /// - Returns: 操作结果
    func accessDownloads<T>(_ action: (URL) throws -> T) throws -> T {
        guard let url = resolveDownloadsURL() else {
            NSLog("[DevDebug] 文件访问: 没有有效的 Downloads bookmark")
            throw FileAccessError.bookmarkResolutionFailed
        }

        let accessing = url.startAccessingSecurityScopedResource()
        NSLog("[DevDebug] 文件访问: 安全范围访问状态: \(accessing), URL: \(url.path)")
        guard accessing else {
            throw FileAccessError.securityScopeAccessFailed
        }

        // 确保在函数返回前释放访问权限
        defer {
            url.stopAccessingSecurityScopedResource()
            NSLog("[DevDebug] 文件访问: 停止安全范围访问")
        }

        return try action(url)
    }

    // MARK: - 辅助方法

    /// 解析已保存的书签获取目录 URL
    ///
    /// - Returns: 目录 URL 或 nil（如果书签无效或已过期）
    private func resolveDownloadsURL() -> URL? {
        guard let bookmarkData = UserDefaults.standard.data(forKey: bookmarkKey) else {
            NSLog("[DevDebug] 文件访问: 没有 bookmark 数据")
            return nil
        }

        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            NSLog("[DevDebug] 文件访问: 解析 bookmark 失败")
            return nil
        }

        // 如果书签已过期，删除并返回 nil
        if isStale {
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            NSLog("[DevDebug] 文件访问: bookmark 已过期")
            return nil
        }

        // 验证路径仍然有效
        let expectedPath = normalizedPath(for: expectedDownloadsURL())
        let actualPath = normalizedPath(for: url)
        guard actualPath == expectedPath else {
            NSLog("[DevDebug] 文件访问: 路径不匹配, actual=\(actualPath), expected=\(expectedPath)")
            return nil
        }

        return url
    }

    /// 获取默认的 Downloads 目录 URL
    ///
    /// - Returns: ~/Downloads 目录
    private func expectedDownloadsURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    /// 标准化路径（处理符号链接等）
    ///
    /// - Parameter url: 要标准化的 URL
    /// - Returns: 标准化后的路径字符串
    private func normalizedPath(for url: URL) -> String {
        (url.resolvingSymlinksInPath().path as NSString).standardizingPath
    }
}