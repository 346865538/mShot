//
//  DefaultScreenCaptureService.swift
//  mShot
//
//  屏幕截图服务默认实现
//  使用 CoreGraphics 框架捕获屏幕内容，支持多显示器和坐标转换
//

import CoreGraphics
import AppKit

/// 屏幕截图服务默认实现
/// 利用 CGDisplayCreateImage API 进行屏幕捕获
/// 支持：
/// - 多显示器环境
/// - 坐标系统转换（用户坐标 -> 图像坐标）
/// - 区域裁剪
/// - 单一像素取色（取色功能）
struct DefaultScreenCaptureService: ScreenCaptureService {

    // MARK: - ScreenCaptureService 协议实现

    /// 捕获指定区域的屏幕内容
    ///
    /// 实现逻辑：
    /// 1. 验证显示器有效性
    /// 2. 执行全屏捕获
    /// 3. 计算目标区域在图像中的坐标（考虑缩放和坐标系差异）
    /// 4. 裁剪并返回指定区域
    ///
    /// 坐标转换说明：
    /// - macOS 使用左下角原点（Core Graphics 坐标）
    /// - 屏幕坐标通常使用左上角原点
    /// - 需要进行 Y 轴翻转转换
    ///
    /// - Parameters:
    ///   - rect: 要捕获的矩形区域（屏幕坐标）
    ///   - displayID: 目标显示器的 CGDirectDisplayID
    ///   - screenFrame: 显示器的屏幕框架（bounds）
    /// - Returns: 裁剪后的 CGImage
    /// - Throws: ScreenCaptureError
    func capture(rect: CGRect, on displayID: CGDirectDisplayID, screenFrame: CGRect) throws -> CGImage {
        // 步骤1: 验证显示器有效性
        guard displayID != kCGNullDirectDisplay else {
            throw ScreenCaptureError.noMainDisplay
        }

        // 步骤2: 执行全屏捕获
        // 捕获整个显示器画面，然后从中裁剪目标区域
        guard let screenshot = CGDisplayCreateImage(displayID) else {
            throw ScreenCaptureError.captureFailed
        }

        // 步骤3: 坐标正规化和边界裁剪
        let normalizedRect = rect.standardized  // 确保 rect 是标准格式（min < max）
        let clippedRect = normalizedRect.intersection(screenFrame)  // 裁剪到屏幕边界

        // 验证裁剪结果有效
        guard !clippedRect.isNull, clippedRect.width >= 1, clippedRect.height >= 1 else {
            throw ScreenCaptureError.invalidRect
        }

        // 步骤4: 计算图像坐标
        // 获取截图的实际尺寸（可能包含 Retina 缩放）
        let imageWidth = screenshot.width
        let imageHeight = screenshot.height

        // 计算缩放比例（图像像素 / 屏幕点）
        let scaleX = CGFloat(imageWidth) / screenFrame.width
        let scaleY = CGFloat(imageHeight) / screenFrame.height

        // 将屏幕坐标转换为图像局部坐标（相对于屏幕左上角）
        let localRect = CGRect(
            x: clippedRect.minX - screenFrame.minX,
            y: clippedRect.minY - screenFrame.minY,
            width: clippedRect.width,
            height: clippedRect.height
        )

        // 步骤5: 特殊处理 - 单像素取色
        // 当捕获区域非常小（1x1）时，使用中心点取色
        if clippedRect.width <= 1, clippedRect.height <= 1 {
            let localPoint = CGPoint(x: localRect.midX, y: localRect.midY)

            // 计算像素位置（考虑 Y 轴翻转）
            let pixelX = clamp(
                Int((localPoint.x * scaleX).rounded(.down)),
                lower: 0,
                upper: max(0, imageWidth - 1)
            )
            // Y 坐标从底部计算，需要翻转
            let pixelYFromBottom = clamp(
                Int((localPoint.y * scaleY).rounded(.down)),
                lower: 0,
                upper: max(0, imageHeight - 1)
            )
            let pixelY = imageHeight - 1 - pixelYFromBottom

            let pixelRect = CGRect(x: pixelX, y: pixelY, width: 1, height: 1)

            guard let pixelImage = screenshot.cropping(to: pixelRect) else {
                throw ScreenCaptureError.invalidRect
            }
            return pixelImage
        }

        // 步骤6: 多像素区域裁剪
        // 计算源图像中的裁剪区域（考虑 Y 轴翻转）
        let sourceMinX = Int(floor(localRect.minX * scaleX))
        let sourceMaxX = Int(ceil(localRect.maxX * scaleX))
        let sourceMinYBottom = Int(floor(localRect.minY * scaleY))  // 从底部计算
        let sourceMaxYBottom = Int(ceil(localRect.maxY * scaleY))

        // 应用边界约束（确保不超出图像范围）
        let x0 = clamp(sourceMinX, lower: 0, upper: imageWidth)
        let x1 = clamp(sourceMaxX, lower: 0, upper: imageWidth)
        // Y 坐标翻转：图像坐标系原点在左下角
        let y0 = clamp(imageHeight - sourceMaxYBottom, lower: 0, upper: imageHeight)
        let y1 = clamp(imageHeight - sourceMinYBottom, lower: 0, upper: imageHeight)

        let cropWidth = x1 - x0
        let cropHeight = y1 - y0

        guard cropWidth >= 1, cropHeight >= 1 else {
            throw ScreenCaptureError.invalidRect
        }

        let cropRect = CGRect(x: x0, y: y0, width: cropWidth, height: cropHeight)
        guard let cropped = screenshot.cropping(to: cropRect) else {
            throw ScreenCaptureError.invalidRect
        }

        return cropped
    }

    // MARK: - 辅助方法

    /// 数值约束函数
    /// 确保值在指定范围内
    ///
    /// - Parameters:
    ///   - value: 要约束的值
    ///   - lower: 下界
    ///   - upper: 上界
    /// - Returns: 约束后的值
    private func clamp(_ value: Int, lower: Int, upper: Int) -> Int {
        min(max(value, lower), upper)
    }
}