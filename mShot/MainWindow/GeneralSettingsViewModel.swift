//
//  GeneralSettingsViewModel.swift
//  mShot
//
//  通用设置 ViewModel
//  管理快捷键配置、状态消息等通用设置
//

import Foundation
import Combine

/// 通用设置 ViewModel
/// 负责管理快捷键绑定的加载、保存和冲突检测
/// 使用 @MainActor 确保所有操作在主线程执行（UI 更新）
@MainActor
final class GeneralSettingsViewModel: ObservableObject {

    // MARK: - Published 属性（绑定 UI）

    /// 截图快捷键绑定
    /// 对应用户输入的快捷键组合
    @Published var captureBinding: HotkeyBinding?

    /// OCR 快捷键绑定
    @Published var ocrBinding: HotkeyBinding?

    /// 取色快捷键绑定
    @Published var colorPickBinding: HotkeyBinding?

    /// 状态消息
    /// 显示操作结果（成功/失败提示）
    @Published var statusMessage: String?

    // MARK: - 私有属性

    /// 快捷键配置存储
    private let store: HotkeySettingsStore

    /// 快捷键服务
    /// 用于注册/注销系统快捷键
    private let hotkeyService: GlobalHotkeyApplying

    /// 快捷键触发回调
    /// 当快捷键被按下时执行对应操作
    private let onCapture: HotkeyAction
    private let onOCR: HotkeyAction
    private let onColorPick: HotkeyAction

    // MARK: - 初始化

    /// 初始化通用设置 ViewModel
    ///
    /// - Parameters:
    ///   - store: 快捷键配置存储
    ///   - hotkeyService: 快捷键服务
    ///   - onCapture: 截图快捷键回调
    ///   - onOCR: OCR 快捷键回调
    ///   - onColorPick: 取色快捷键回调
    init(
        store: HotkeySettingsStore,
        hotkeyService: GlobalHotkeyApplying,
        onCapture: @escaping HotkeyAction = {},
        onOCR: @escaping HotkeyAction = {},
        onColorPick: @escaping HotkeyAction = {}
    ) {
        self.store = store
        self.hotkeyService = hotkeyService
        self.onCapture = onCapture
        self.onOCR = onOCR
        self.onColorPick = onColorPick
    }

    // MARK: - 生命周期

    /// 析构函数
    /// marked as nonisolated because the class is marked @MainActor
    nonisolated deinit {}

    // MARK: - 公开方法

    /// 从存储加载快捷键配置
    ///
    /// 流程：
    /// 1. 从持久化存储读取配置
    /// 2. 更新 Published 属性（触发 UI 更新）
    /// 3. 失败时设置错误消息
    func load() {
        do {
            let settings = try store.loadHotkeySettings()
            captureBinding = settings.capture
            ocrBinding = settings.ocr
            colorPickBinding = settings.colorPick
            statusMessage = nil
        } catch {
            // 加载失败时清空绑定并显示错误
            captureBinding = nil
            ocrBinding = nil
            colorPickBinding = nil
            statusMessage = "读取快捷键配置失败"
        }
    }

    /// 保存快捷键配置
    ///
    /// 流程：
    /// 1. 检查快捷键冲突
    /// 2. 持久化保存到存储
    /// 3. 注册到系统快捷键服务
    ///
    /// - Returns: 保存是否成功
    @discardableResult
    func save() -> Bool {
        // 步骤1: 冲突检测
        if hasBindingConflict {
            statusMessage = "快捷键冲突，请设置不同组合键"
            return false
        }

        // 步骤2: 构建配置对象
        let settings = HotkeySettings(
            capture: captureBinding,
            ocr: ocrBinding,
            colorPick: colorPickBinding
        )

        // 步骤3: 持久化保存
        do {
            try store.saveHotkeySettings(settings)
        } catch {
            statusMessage = "保存失败"
            return false
        }

        // 步骤4: 注册到系统
        do {
            try hotkeyService.apply(
                capture: captureBinding,
                ocr: ocrBinding,
                colorPick: colorPickBinding,
                onCapture: onCapture,
                onOCR: onOCR,
                onColorPick: onColorPick
            )
            statusMessage = "保存成功"
            return true
        } catch {
            statusMessage = "快捷键注册失败，请更换组合键"
            return false
        }
    }

    // MARK: - 私有方法

    /// 检查快捷键冲突
    /// 确保三个快捷键互不相同
    ///
    /// - Returns: 是否存在冲突
    private var hasBindingConflict: Bool {
        // 检查截图与 OCR 冲突
        if let captureBinding, let ocrBinding, captureBinding == ocrBinding {
            return true
        }

        // 检查截图与取色冲突
        if let captureBinding, let colorPickBinding, captureBinding == colorPickBinding {
            return true
        }

        // 检查 OCR 与取色冲突
        if let ocrBinding, let colorPickBinding, ocrBinding == colorPickBinding {
            return true
        }

        return false
    }
}