//
//  ImageExportService.swift
//  mShot
//
//  图片导出服务协议及错误类型
//  定义将 CGImage 保存到文件系统的接口
//

import CoreGraphics
import Foundation

// MARK: - 错误类型

/// 图片导出操作可能发生的错误
enum ImageExportError: Error {

    /// 图像格式转换失败
    /// CGImage 无法转换为所需格式
    case conversionFailed

    /// 文件写入失败
    /// 可能是权限问题或磁盘空间不足
    case writeFailed

    /// 无效的目录
    /// 指定的保存路径不存在或无法访问
    case invalidDirectory
}

// MARK: - 服务协议

/// 图片导出服务协议
/// 定义将图像保存到文件系统的能力
protocol ImageExportService {

    /// 保存图像到指定目录
    ///
    /// - Parameters:
    ///   - cgImage: 要保存的 CGImage
    ///   - directory: 目标目录（nil 表示使用默认目录）
    ///   - filename: 文件名（nil 表示自动生成）
    /// - Returns: 保存后的文件 URL
    /// - Throws: ImageExportError 相关错误
    func save(cgImage: CGImage, to directory: URL?, filename: String?) throws -> URL
}