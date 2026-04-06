//
//  PermissionService.swift
//  mShot
//
//  屏幕录制权限服务协议
//  定义屏幕截图权限检查和申请的相关接口
//

/// 屏幕录制权限服务协议
/// 封装 macOS 屏幕录制权限的检查和申请逻辑
/// 实现此协议可支持不同的权限检查策略
protocol PermissionService {

    /// 检查屏幕录制权限是否已授权
    /// macOS 要求应用必须获得屏幕录制权限才能进行屏幕截图
    ///
    /// - Returns: true 表示已授权，false 表示未授权
    func isScreenCaptureAuthorized() -> Bool

    /// 请求屏幕录制权限
    /// 触发系统权限申请对话框
    /// 注意：此方法会显示系统权限申请窗口
    ///
    /// - Returns: true 表示授权成功，false 表示授权失败或用户拒绝
    func requestScreenCaptureAccess() -> Bool

    /// 打开屏幕录制设置页面
    /// 引导用户手动前往系统设置开启权限
    /// 当自动请求被拒绝时可调用此方法
    func openScreenRecordingSettings()
}