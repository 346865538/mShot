import XCTest
@testable import mShot

private struct StubFileAccessService: FileAccessService {
    let hasAccess: Bool
    let downloadsDirectory: URL?
    let accessDownloadsHandler: ((URL) throws -> Void)?

    init(hasAccess: Bool, downloadsDirectory: URL?, accessDownloadsHandler: ((URL) throws -> Void)? = nil) {
        self.hasAccess = hasAccess
        self.downloadsDirectory = downloadsDirectory
        self.accessDownloadsHandler = accessDownloadsHandler
    }

    func hasDownloadsAccess() -> Bool {
        hasAccess
    }

    func requestDownloadsAccess() async -> Bool {
        hasAccess
    }

    func getDownloadsDirectory() -> URL? {
        downloadsDirectory
    }

    func accessDownloads<T>(_ action: (URL) throws -> T) throws -> T {
        guard let downloadsDirectory else {
            throw FileAccessError.bookmarkResolutionFailed
        }
        try accessDownloadsHandler?(downloadsDirectory)
        return try action(downloadsDirectory)
    }
}

final class DefaultImageExportServiceTests: XCTestCase {
    func test_saveFallsBackToApplicationSupportWhenNoDownloadsAccess() throws {
        let service = DefaultImageExportService(fileAccessService: StubFileAccessService(hasAccess: false, downloadsDirectory: nil))
        let image = try makeImage()

        let fileURL = try service.save(cgImage: image, to: nil, filename: "test_no_access")

        XCTAssertTrue(fileURL.path.contains("Application Support/mShot"))
        XCTAssertEqual(fileURL.lastPathComponent, "test_no_access.png")
        try? FileManager.default.removeItem(at: fileURL)
    }

    func test_saveUsesDownloadsWhenAccessGranted() throws {
        let authorizedDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("mShotTests_Authorized", isDirectory: true)
        let service = DefaultImageExportService(
            fileAccessService: StubFileAccessService(hasAccess: true, downloadsDirectory: authorizedDirectory)
        )
        let image = try makeImage()

        let filename = "test_downloads_access_\(UUID().uuidString)"
        let fileURL = try service.save(cgImage: image, to: nil, filename: filename)

        XCTAssertTrue(fileURL.path.hasPrefix(authorizedDirectory.path))
        XCTAssertEqual(fileURL.lastPathComponent, "\(filename).png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func makeImage() throws -> CGImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: 2,
                height: 2,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let image = context.makeImage() else {
            throw ImageExportError.conversionFailed
        }
        return image
    }
}
