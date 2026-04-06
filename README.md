# mShot

mShot 是一个面向 macOS 14+ 的原生截图工具，支持截图、OCR 文字识别、翻译和屏幕取色功能。

## 功能特性

### 核心功能

- **截图** - 区域框选截图，支持预览和保存
- **OCR 文字识别** - 识别截图中的文字内容
- **翻译** - 将识别出的文字翻译为目标语言
- **屏幕取色** - 获取屏幕上任意位置的像素颜色值

### 快捷键支持

- 全局快捷键绑定，支持自定义快捷键
- 截图快捷键、OCR 快捷键、取色快捷键

### 设置

- 通用设置 - 快捷键配置、启动行为
- LLM 设置 - 翻译服务提供商配置（支持 OpenAI、Anthropic 等）

## 项目技术

- **SwiftUI** - 原生 UI 框架
- **AppKit** - 系统底层能力
- **Vision** - OCR 文字识别
- **XCTest** - 单元测试

## 编译与运行

### 环境要求

- macOS 14.0+
- Xcode 15.0+

### 编译步骤

1. 打开项目：
   ```bash
   open mShot/mShot.xcodeproj
   ```

2. 在 Xcode 中选择 `mShot` scheme

3. 按 `Cmd + R` 运行项目

### 运行测试

```bash
cd mShot
xcodebuild test -scheme mShot -destination 'platform=macOS'
```

## 项目结构

```
mShot/
├── mShot/
│   ├── App/                    # 应用入口
│   ├── MainWindow/             # 主窗口 UI
│   ├── Capture/                # 截图功能
│   ├── OCR/                    # OCR 文字识别
│   ├── Translation/            # 翻译功能
│   ├── ColorPicker/            # 屏幕取色
│   └── Services/               # 底层服务
├── mShotTests/        # 单元测试
└── mShot.xcodeproj/   # Xcode 项目
```