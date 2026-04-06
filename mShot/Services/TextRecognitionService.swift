//
//  TextRecognitionService.swift
//  mShot
//
//  OCR 文字识别服务协议及默认实现
//  使用 Vision 框架实现图像到文本的转换
//

import CoreGraphics
import Foundation
@preconcurrency import Vision

// MARK: - 服务协议

/// 文字识别服务协议
/// 定义从图像中提取文字的能力
/// 支持同步和异步调用模式
protocol TextRecognitionService {

    /// 识别图像中的文字
    ///
    /// - Parameter image: 输入的 CGImage 图像
    /// - Returns: 识别出的文本内容
    /// - Throws: 识别过程中的错误
    func recognizeText(in image: CGImage) async throws -> String
}

// MARK: - 默认实现

/// 基于 Vision 框架的文字识别服务默认实现
/// 使用 VNRecognizeTextRequest 进行光学字符识别（OCR）
/// 支持中文（简体、繁体）和英文识别
struct DefaultVisionTextRecognitionService: TextRecognitionService {

    // MARK: - TextRecognitionService 协议实现

    /// 识别图像中的文字
    ///
    /// 实现细节：
    /// - 使用 Vision 框架的 VNRecognizeTextRequest
    /// - 设置高识别精度模式
    /// - 禁用语言校正（提高速度，适合代码/技术文本）
    /// - 支持多语言识别：简体中文、繁体中文、英语
    /// - 在后台队列执行以避免阻塞主线程
    ///
    /// - Parameter image: 输入的 CGImage 图像
    /// - Returns: 识别出的文本，按行连接
    /// - Throws: Vision 框架错误或图像处理错误
    func recognizeText(in image: CGImage) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                // 创建文字识别请求
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        // 识别失败，抛出错误
                        continuation.resume(throwing: error)
                        return
                    }

                    // 处理识别结果
                    let observations = request.results as? [VNRecognizedTextObservation] ?? []
                    let lines = observations
                        .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }  // 过滤空行

                    // 将多行文本用换行符连接
                    continuation.resume(returning: lines.joined(separator: "\n"))
                }

                // 配置识别选项
                request.recognitionLevel = .accurate  // 高精度模式
                request.usesLanguageCorrection = false  // 禁用语言校正（适合技术文本）
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]  // 支持的语言

                // macOS 13.0+ 自动语言检测
                if #available(macOS 13.0, *) {
                    request.automaticallyDetectsLanguage = true
                }

                // 执行识别请求
                do {
                    let handler = VNImageRequestHandler(cgImage: image, options: [:])
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}