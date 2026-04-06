//
//  mShotApp.swift
//  mShot
//
//  mShot 应用入口点
//  负责初始化所有核心服务、协调器，并构建主应用场景
//

import SwiftUI

/// 应用主入口结构
/// 遵循 SwiftUI App 协议，作为整个应用程序的生命周期管理点
/// 负责：
/// - 初始化核心服务（文件访问、截图、OCR、翻译等）
/// - 配置全局快捷键服务
/// - 构建主窗口场景
@main
struct mShotApp: App {

    // MARK: - 服务依赖注入

    /// 文件访问服务 - 管理对 Downloads 目录等位置的访问权限
    @State private var fileAccessService = DefaultFileAccessService()

    /// 截图协调器 - 管理整个截图工作流的核心控制器
    /// 包含截图、OCR、翻译、取色等功能的业务流程
    @State private var coordinator: CaptureCoordinator?

    /// Downloads 目录访问权限状态
    /// 在应用启动时检查，用于决定是否显示权限申请提示
    @State private var hasDownloadsAccess = false

    /// 全局快捷键服务 - 监听系统级键盘快捷键
    @State private var hotkeyService: GlobalHotkeyService?

    // MARK: - 配置存储

    /// LLM 配置持久化存储
    /// 使用 Keychain 存储翻译服务的 API 配置（API Key 等敏感信息）
    private let configStore = KeychainLLMConfigStore(service: "com.yz.mShot.llm.config")

    /// 翻译服务 - 调用 LLM API 进行文本翻译
    private let llmTranslationService: LLMTranslationService = DefaultLLMTranslationService()

    // MARK: - 场景构建

    var body: some Scene {
        WindowGroup {
            // 根据协调器初始化状态显示不同内容
            Group {
                if let coordinator = coordinator {
                    // 协调器已初始化，显示主窗口视图
                    MainWindowView(
                        coordinator: coordinator,
                        configStore: configStore,
                        hotkeyStore: configStore,
                        hotkeyService: hotkeyService ?? GlobalHotkeyService(),
                        hasDownloadsAccess: hasDownloadsAccess
                    )
                    .onAppear {
                        // 应用启动时准备协调器
                        coordinator.prepareOnLaunch()
                    }
                } else {
                    // 协调器初始化中，显示加载指示器
                    ProgressView()
                        .onAppear {
                            initializeCoordinator()
                        }
                }
            }
        }
    }

    // MARK: - 初始化逻辑

    /// 初始化截图协调器和相关服务
    /// 此方法在应用启动时异步调用，负责：
    /// 1. 检查文件访问权限
    /// 2. 如果未授权，自动请求用户授权访问 Downloads
    /// 3. 创建所有核心服务实例
    /// 4. 配置全局快捷键
    private func initializeCoordinator() {
        // 步骤1: 检查 Downloads 目录访问权限
        var accessGranted = fileAccessService.hasDownloadsAccess()

        // 步骤2: 如果未授权，自���请求用户授权
        if !accessGranted {
            NSLog("[DevDebug] 应用启动: 未检测到 Downloads 访问权限，尝试请求授权")
            // 使用 Task 在主线程异步请求授权
            // 注意: requestDownloadsAccess 是异步方法，会弹出 NSOpenPanel 让用户选择
            Task { @MainActor in
                let authResult = await fileAccessService.requestDownloadsAccess()
                await MainActor.run {
                    self.hasDownloadsAccess = authResult
                    if authResult {
                        NSLog("[DevDebug] 应用启动: 用户授权成功")
                    } else {
                        NSLog("[DevDebug] 应用启动: 用户未授权或取消")
                    }
                    // 授权完成后继续初始化协调器
                    self.createCoordinator()
                }
            }
        } else {
            hasDownloadsAccess = accessGranted
            // 已授权，直接创建协调器
            createCoordinator()
        }
    }

    /// 创建截图协调器并注册快捷键
    /// 在用户授权或已检测到授权后调用
    private func createCoordinator() {
        // 创建截图协调器，注入所有依赖服务
        let newCoordinator = CaptureCoordinator(
            permissionService: DefaultPermissionService(), // 权限检查服务
            mainWindowController: DefaultMainWindowController(), // 主窗口控制器
            screenCaptureService: DefaultScreenCaptureService(), // 屏幕截图服务
            imageExportService: DefaultImageExportService( // 图片导出服务
                fileAccessService: fileAccessService
            ),
            clipboardService: DefaultClipboardService(), // 剪贴板服务
            textRecognitionService: DefaultVisionTextRecognitionService(), // OCR 服务
            llmConfigStore: configStore, // LLM 配置存储
            llmTranslationService: llmTranslationService, // 翻译服务
            selectionOverlayController: DefaultSelectionOverlayController() // 选区覆盖层控制器
        )
        coordinator = newCoordinator

        // 初始化全局快捷键服务
        let service = GlobalHotkeyService()
        hotkeyService = service

        // 从存储加载快捷键配置并注册
        do {
            let hotkeys = try configStore.loadHotkeySettings()
            try service.apply(
                capture: hotkeys.capture, // 截图快捷键
                ocr: hotkeys.ocr, // OCR 快捷键
                colorPick: hotkeys.colorPick, // 取色快捷键
                onCapture: { newCoordinator.startCapture() }, // 截图回调
                onOCR: { newCoordinator.startOCRCapture() }, // OCR 回调
                onColorPick: { newCoordinator.startColorPick() } // 取色回调
            )
        } catch {
            // 启动阶段不阻断���流程
            // 如果快捷键注册失败，应用仍可正常运行（用户可在设置中重新配置）
        }
    }
}