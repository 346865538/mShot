//
//  ContentView.swift
//  mShot
//
//  占位视图 - 当前未在应用中使用
//  保留用于可能的预览或测试目的
//

import SwiftUI

/// 内容视图占位符
/// 注意：此文件当前未被应用使用
/// 应用实际主界面位于 MainWindowView
/// 保留此文件用于：
/// - SwiftUI 预览功能测试
/// - 未来可能的扩展（如欢迎页面、教程等）
struct ContentView: View {

    /// 视图主体内容
    /// 显示一个简单的 Hello World 示例
    var body: some View {
        VStack {
            // 系统图标示例
            Image(systemName: "globe")
                .imageScale(.large)    // 大尺寸图标
                .foregroundStyle(.tint) // 使用主题色

            // 示例文本
            Text("Hello, world!")
        }
        .padding()
    }
}

// MARK: - 预览提供者

#Preview {
    ContentView()
}