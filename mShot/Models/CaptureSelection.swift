//
//  CaptureSelection.swift
//  mShot
//
//  截图选区数据模型
//  定义用户在屏幕上框选的区域范围
//

import CoreGraphics

/// 截图选区结构体
/// 表示用户在截图过程中框选的矩形区域
/// 选区由起点和终点坐标定义，支持归一化处理和边界约束
struct CaptureSelection {

    // MARK: - 属性

    /// 选区起点坐标
    /// 用户按下鼠标时的屏幕坐标
    /// 坐标系统基于主屏幕左上角为原点
    let start: CGPoint

    /// 选区终点坐标
    /// 用户释放鼠标时的屏幕坐标
    /// 可能位于起点的任意方向
    let end: CGPoint

    // MARK: - 计算属性

    /// 归一化矩形区域
    /// 将任意方向的起点-终点转换为标准矩形
    /// 无论用户拖拽方向如何，始终返回正确左上角的矩形
    ///
    /// 计算逻辑：
    /// - x, y: 取起点和终点的较小值作为左上角
    /// - width, height: 取两点之间的绝对距离
    var normalizedRect: CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    /// 选区有效性检查
    /// 要求选区最小尺寸至少 2x2 像素
    /// 避免用户误触或过小选区导致的问题
    var isValid: Bool {
        normalizedRect.width >= 2 && normalizedRect.height >= 2
    }

    // MARK: - 方法

    /// 边界约束处理
    /// 将选区矩形裁剪到指定边界范围内
    /// 确保截图区域不会超出屏幕边界
    ///
    /// - Parameter bounds: 边界矩形（通常是屏幕bounds）
    /// - Returns: 裁剪后的有效矩形区域
    func clamped(to bounds: CGRect) -> CGRect {
        normalizedRect.intersection(bounds)
    }
}