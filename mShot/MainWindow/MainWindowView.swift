import SwiftUI

struct MainWindowView: View {
    @ObservedObject var coordinator: CaptureCoordinator
    let hasDownloadsAccess: Bool

    @State private var isShowingSettings = false
    @StateObject private var settingsViewModel: LLMSettingsViewModel
    @StateObject private var generalSettingsViewModel: GeneralSettingsViewModel

    private enum SettingsTab: String, CaseIterable {
        case general = "通用"
        case translationLLM = "翻译LLM"
    }

    @State private var activeSettingsTab: SettingsTab = .general

    init(
        coordinator: CaptureCoordinator,
        configStore: LLMConfigStore,
        hotkeyStore: HotkeySettingsStore,
        hotkeyService: GlobalHotkeyApplying,
        hasDownloadsAccess: Bool
    ) {
        self.coordinator = coordinator
        self.hasDownloadsAccess = hasDownloadsAccess
        _settingsViewModel = StateObject(wrappedValue: LLMSettingsViewModel(store: configStore))
        _generalSettingsViewModel = StateObject(
            wrappedValue: GeneralSettingsViewModel(
                store: hotkeyStore,
                hotkeyService: hotkeyService,
                onCapture: { coordinator.startCapture() },
                onOCR: { coordinator.startOCRCapture() },
                onColorPick: { coordinator.startColorPick() }
            )
        )
    }

    private var captureSections: [CaptureDisplaySection] {
        CaptureDisplaySections.compose(
            hasDownloadsAccess: hasDownloadsAccess,
            userMessage: coordinator.userMessage,
            ocrText: coordinator.ocrDisplayText,
            translationText: coordinator.translationDisplayText,
            colorText: coordinator.colorDisplayText
        )
    }


    var body: some View {
        ZStack {
            MainWindowVisualStyle.windowBackground
      .ignoresSafeArea()

            Group {
                if isShowingSettings {
                    settingsContent
                } else {
                    captureContent
                }
            }
            .padding(MainWindowVisualStyle.pagePadding)
        }
        .frame(minWidth: 420, minHeight: 220)
    }

    private var captureContent: some View {
        HStack(spacing: MainWindowVisualStyle.sectionSpacing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(captureSections) { section in
                        captureSectionView(section)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(12)
            }
            .frame(minWidth: 280, minHeight: 180)
            .darkCard()

            VStack(spacing: 10) {
                Button("截图", action: coordinator.startCapture)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(MainWindowVisualStyle.accentAmber)

                Button("OCR", action: coordinator.startOCRCapture)
                    .buttonStyle(.bordered)

                Button("翻译", action: coordinator.startTranslation)
                    .buttonStyle(.bordered)

                Button("取色", action: coordinator.startColorPick)
                    .buttonStyle(.bordered)

                Button("设置") {
                    settingsViewModel.load()
                    generalSettingsViewModel.load()
                    activeSettingsTab = .general
                    isShowingSettings = true
                }
                .buttonStyle(.bordered)
            }
            .frame(width: 96)
            .controlSize(.large)
        }
    }

    @ViewBuilder
    private func captureSectionView(_ section: CaptureDisplaySection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title = section.title, !title.isEmpty {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if section.kind == .color {
                Text(section.body)
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                    .foregroundStyle(MainWindowVisualStyle.accentAmber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(MainWindowVisualStyle.accentAmber.opacity(0.12), in: Capsule())
                    .textSelection(.enabled)
            } else {
                Text(section.body)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(10)
        .background(
            Color.white.opacity(0.62),
            in: RoundedRectangle(
                cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                style: .continuous
            )
        )
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: MainWindowVisualStyle.sectionSpacing) {
            settingsHeader

            Group {
                switch activeSettingsTab {
                case .general:
                    generalSettingsView
                case .translationLLM:
                    translationLLMSettingsView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .darkCard()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var settingsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("返回") {
                    isShowingSettings = false
                }
                .buttonStyle(.bordered)

                Spacer()
            }

            Picker("", selection: $activeSettingsTab) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(12)
        .darkCard()
    }

    private var generalSettingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                hotkeyGroupCard(
                    title: "截图快捷键",
                    binding: $generalSettingsViewModel.captureBinding,
                    clearAction: { generalSettingsViewModel.captureBinding = nil }
                )

                hotkeyGroupCard(
                    title: "OCR 快捷键",
                    binding: $generalSettingsViewModel.ocrBinding,
                    clearAction: { generalSettingsViewModel.ocrBinding = nil }
                )

                hotkeyGroupCard(
                    title: "取色快捷键",
                    binding: $generalSettingsViewModel.colorPickBinding,
                    clearAction: { generalSettingsViewModel.colorPickBinding = nil }
                )

                Button("保存") {
                    _ = generalSettingsViewModel.save()
                }
                .buttonStyle(.borderedProminent)
                .tint(MainWindowVisualStyle.accentAmber)
                .controlSize(.large)

                if let statusMessage = generalSettingsViewModel.statusMessage,
                   !statusMessage.isEmpty,
                   let tone = StatusMessageStyleResolver.tone(for: statusMessage) {
                    Text(statusMessage)
                        .font(.callout)
                        .foregroundStyle(MainWindowVisualStyle.statusForeground(for: tone))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            MainWindowVisualStyle.statusBackground(for: tone),
                            in: RoundedRectangle(
                                cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                                style: .continuous
                            )
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(14)
        }
    }

    @ViewBuilder
    private func hotkeyGroupCard(
        title: String,
        binding: Binding<HotkeyBinding?>,
        clearAction: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                HotkeyRecorderField(binding: binding)
                    .frame(height: 30)

                Button("清空", action: clearAction)
                    .buttonStyle(.bordered)
            }
        }
        .padding(10)
        .background(
            Color.white.opacity(0.62),
            in: RoundedRectangle(
                cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                style: .continuous
            )
        )
    }

    private var translationLLMSettingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("翻译源")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Picker("翻译源", selection: $settingsViewModel.providerType) {
                        ForEach(TranslationProvider.allCases, id: \.self) { provider in
                            Text(provider.rawValue).tag(provider)
                        }
                    }
                    .pickerStyle(.automatic)
                }
                .padding(10)
                .background(
                    Color.white.opacity(0.62),
                    in: RoundedRectangle(
                        cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                        style: .continuous
                    )
                )

                if settingsViewModel.providerType != .googleTranslate {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("API Base URL")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("https://api.example.com/v1", text: $settingsViewModel.apiBaseURL)
                            .textFieldStyle(.roundedBorder)

                        if settingsViewModel.providerType == .cloudLLM {
                            Text("API Key")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            SecureField("请输入 API Key", text: $settingsViewModel.apiKey)
                                .textFieldStyle(.roundedBorder)
                        }

                        Text("Model ID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("请输入模型 ID", text: $settingsViewModel.modelID)
                            .textFieldStyle(.roundedBorder)
                    }
                    .padding(10)
                    .background(
                        Color.white.opacity(0.62),
                        in: RoundedRectangle(
                            cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                            style: .continuous
                        )
                    )
                }

                Button("保存") {
                    _ = settingsViewModel.save()
                }
                .buttonStyle(.borderedProminent)
                .tint(MainWindowVisualStyle.accentAmber)
                .controlSize(.large)

                if let statusMessage = settingsViewModel.statusMessage,
                   !statusMessage.isEmpty,
                   let tone = StatusMessageStyleResolver.tone(for: statusMessage) {
                    Text(statusMessage)
                        .font(.callout)
                        .foregroundStyle(MainWindowVisualStyle.statusForeground(for: tone))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            MainWindowVisualStyle.statusBackground(for: tone),
                            in: RoundedRectangle(
                                cornerRadius: MainWindowVisualStyle.controlCornerRadius,
                                style: .continuous
                            )
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(14)
        }
    }
}

private struct PreviewLLMConfigStore: LLMConfigStore, HotkeySettingsStore {
    func loadConfig() throws -> LLMConfig { .empty }
    func saveConfig(_ config: LLMConfig) throws {}

    func loadHotkeySettings() throws -> HotkeySettings {
        .init(capture: nil, ocr: nil)
    }

    func saveHotkeySettings(_ settings: HotkeySettings) throws {}
}

@MainActor
private final class PreviewHotkeyService: GlobalHotkeyApplying {
    func apply(
        capture: HotkeyBinding?,
        ocr: HotkeyBinding?,
        colorPick: HotkeyBinding?,
        onCapture: @escaping HotkeyAction,
        onOCR: @escaping HotkeyAction,
        onColorPick: @escaping HotkeyAction
    ) throws {}

    nonisolated deinit {}
}

#Preview {
    MainWindowView(
        coordinator: CaptureCoordinator(
            permissionService: DefaultPermissionService(),
            mainWindowController: DefaultMainWindowController(),
            screenCaptureService: DefaultScreenCaptureService(),
            imageExportService: DefaultImageExportService(),
            clipboardService: DefaultClipboardService(),
            textRecognitionService: DefaultVisionTextRecognitionService(),
            selectionOverlayController: DefaultSelectionOverlayController()
        ),
        configStore: PreviewLLMConfigStore(),
        hotkeyStore: PreviewLLMConfigStore(),
        hotkeyService: PreviewHotkeyService(),
        hasDownloadsAccess: false
    )
}
