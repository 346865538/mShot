//
//  DefaultPermissionService.swift
//  mShot
//
//  屏幕录制权限服务默认实现
//  使用 CoreGraphics 框架提供的系统 API 检查和请求权限
//

import CoreGraphics
import AppKit

/// 屏幕录制权限服务默认实现
/// 利用 macOS 11.0+ 提供的 CoreGraphics API 进行权限管理
struct DefaultPermissionService: PermissionService {

    // MARK: - PermissionService 协议实现

    /// 检查屏幕录制权限状态
    /// 使用 CGPreflightScreenCaptureAccess 检查应用是否有屏幕录制权限
    ///
    /// - Returns: 权限授权状态
    /// - Note: 此方法仅在 macOS 11.0+ 可用
    func isScreenCaptureAuthorized() -> Bool {
        // 使用 CGPreflightScreenCaptureAccess 检查屏幕录制权限
        // 仅在 macOS 11.0+ 可用
        if #available(macOS 11.0, *) {
            return CGPreflightScreenCaptureAccess()
        } else {
            // 旧版本系统，假设无权限
            // macOS 11 之前的系统权限管理方式不同
            return false
        }
    }

    /// 请求屏幕录制权限
    /// 触发系统权限申请对话框
    /// 用户同意后，应用将获得屏幕录制权限
    ///
    /// - Returns: 请求结果（注意：即使返回 true，也需要再次检查实际授权状态）
    /// - Note: 此方法仅在 macOS 11.0+ 可用
    func requestScreenCaptureAccess() -> Bool {
        // 使用 CGRequestScreenCaptureAccess 请求权限
        // 仅在 macOS 11.0+ 可用
        if #available(macOS 11.0, *) {
            return CGRequestScreenCaptureAccess()
        } else {
            return false
        }
    }

    /// 打开屏幕录制设置页面
    /// 导航到系统偏好设置的隐私与安全 > 屏幕录制
    /// 适用于用户拒绝自动请求后的手动授权场景
    func openScreenRecordingSettings() {
        // 打开系统偏好设置中的屏幕录制/隐私与安全设置
        // 使用 URL Scheme 打开系统设置面板
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}