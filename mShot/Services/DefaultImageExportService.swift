import CoreGraphics
import AppKit
import Foundation

@MainActor
struct DefaultImageExportService: ImageExportService {
    private let fileAccessService: FileAccessService?

    init(fileAccessService: FileAccessService? = nil) {
        self.fileAccessService = fileAccessService
    }

    func save(cgImage: CGImage, to directory: URL? = nil, filename: String? = nil) throws -> URL {
        let saveDir: URL
        let requiresDownloadsAccess: Bool

        NSLog("[DevDebug] 图片导出: save() 开始, fileAccessService=\(String(describing: fileAccessService))")
        if let directory = directory {
            saveDir = directory
            requiresDownloadsAccess = false
            NSLog("[DevDebug] 图片导出: 使用传入的目录: \(saveDir.path)")
        } else if let fileAccessService = fileAccessService,
                  fileAccessService.hasDownloadsAccess(),
                  let downloadsDir = fileAccessService.getDownloadsDirectory() {
            saveDir = downloadsDir
            requiresDownloadsAccess = true
            NSLog("[DevDebug] 图片导出: 使用 Downloads 目录: \(saveDir.path)")
        } else {
            saveDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                .appendingPathComponent("mShot", isDirectory: true)
            requiresDownloadsAccess = false
            NSLog("[DevDebug] 图片导出: 使用 Application Support 目录: \(saveDir.path)")
        }

        if !FileManager.default.fileExists(atPath: saveDir.path) {
            do {
                try FileManager.default.createDirectory(at: saveDir, withIntermediateDirectories: true)
            } catch {
                NSLog("[DevDebug] 图片导出: 创建目录失败: \(error)")
                throw ImageExportError.invalidDirectory
            }
        }

        let name = filename ?? generateFilename()
        let url = saveDir.appendingPathComponent(name).appendingPathExtension("png")

        let nsImage = NSImage(cgImage: cgImage, size: NSSize.zero)

        guard let tiffData = nsImage.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            throw ImageExportError.conversionFailed
        }

        do {
            if requiresDownloadsAccess, let fileAccessService = fileAccessService {
                NSLog("[DevDebug] 图片导出: 使用安全范围访问写入 Downloads: \(url.path)")
                try fileAccessService.accessDownloads { _ in
                    try pngData.write(to: url)
                }
            } else {
                NSLog("[DevDebug] 图片导出: 直接写入文件: \(url.path)")
                try pngData.write(to: url)
            }
            NSLog("[DevDebug] 图片导出: 保存成功: \(url.path)")
        } catch {
            NSLog("[DevDebug] 图片导出: 保存失败: \(error)")
            throw ImageExportError.writeFailed
        }

        return url
    }

    private func generateFilename() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyyMMdd_HHmmss"
        let dateString = dateFormatter.string(from: Date())
        return "Screenshot_\(dateString)"
    }
}
