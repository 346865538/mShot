//
//  ScreenCaptureService.swift
//  mShot
//
//  屏幕截图服务协议及错误类型
//  定义屏幕截图的核心接口和错误处理
//

import CoreGraphics

// MARK: - 错误类型

/// 屏幕截���操作可能发生的错误
enum ScreenCaptureError: Error {

    /// 截图操作失败
    /// 可能是由于权限问题或系统资源不足
    case captureFailed

    /// 无效的截图区域
    /// 指定的矩形区域不合法（如负尺寸）
    case invalidRect

    /// 无法确定主显示器
    /// 系统没有可用的显示设备
    case noMainDisplay
}

// MARK: - 服务协议

/// 屏幕截图服务协议
/// 定义屏幕截图的核心能力
/// 实现此协议可支持不同的截图方式（如全屏、区域、窗口等）
protocol ScreenCaptureService {

    /// 捕获指定区域的屏幕内容
    ///
    /// - Parameters:
    ///   - rect: 要捕获的矩形区域（相对于屏幕坐标）
    ///   - displayID: 目标显示器的标识符
    ///   - screenFrame: 显示器的完整屏幕框架（用于坐标转换）
    /// - Returns: 捕获的图像数据
    /// - Throws: ScreenCaptureError 相关错误
    func capture(rect: CGRect, on displayID: CGDirectDisplayID, screenFrame: CGRect) throws -> CGImage
}