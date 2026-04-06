//
//  CaptureResult.swift
//  mShot
//
//  截图结果数据模型
//  表示一次截图操作完成后返回的结果数据
//

import AppKit

/// 截图结果结构体
/// 作为截图操作完成后的返回值容器
/// 包含截图产生的图像数据，供后续处理使用（保存、OCR识别等）
struct CaptureResult {

    /// 截图产生的图像
    /// 使用 NSImage 以支持 macOS 原生图像处理
    /// 图像可能包含透明通道（PNG格式）
    let image: NSImage
}