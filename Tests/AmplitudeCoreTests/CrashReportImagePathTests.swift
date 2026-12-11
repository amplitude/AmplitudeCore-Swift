//
//  CrashReportImagePathTests.swift
//  AmplitudeCore
//

import XCTest
@testable import AmplitudeCore

final class CrashReportImagePathTests: XCTestCase {

    private static let binaryImagesHeader = "\nBinary Images:\n"

    func testReportListsImageBasenamesWithoutPaths() throws {
        var info = Dl_info()
        XCTAssertNotEqual(dladdr(#dsohandle, &info), 0)
        let imagePath = try XCTUnwrap(info.dli_fname.map { String(cString: $0) })
        let imageName = (imagePath as NSString).lastPathComponent
        XCTAssertNotEqual(imagePath, imageName, "test image path has no directory to leak")

        let report = try writeReport()

        XCTAssertFalse(report.contains(imagePath), "crash report contains a full image path")
        let images = try binaryImageLines(in: report)
        XCTAssertFalse(images.isEmpty)
        for line in images {
            XCTAssertTrue(line.hasPrefix("0x"), "missing load address: \(line)")
            XCTAssertFalse(line.contains("/"), "image line contains a path: \(line)")
        }
        XCTAssertTrue(images.contains { $0.hasSuffix("  \(imageName)") },
                      "test image \(imageName) not listed under Binary Images")
    }

    func testRemovingImagePathsKeepsAddressesAndBasenames() throws {
        let header = """
        Fatal Signal: SIGSEGV (11) - code: 1, address: 0x0
        Call Stack:
          0  Shop  0x100004000  main + 16

        """
        let report = header + """
        \(Self.binaryImagesHeader)\
        0x100000000  /private/var/containers/Bundle/Application/1A2B3C4D-PATH-MARKER/Shop.app/Shop
        0x1a0000000  /usr/lib/system/libsystem_kernel.dylib
        0x1b0000000  Already Basename

        """

        let sanitized = CrashCatcher.removingImagePaths(from: report)

        XCTAssertFalse(sanitized.contains("PATH-MARKER"))
        XCTAssertFalse(sanitized.contains("/usr/lib"))
        XCTAssertEqual(try binaryImageLines(in: sanitized), [
            "0x100000000  Shop",
            "0x1a0000000  libsystem_kernel.dylib",
            "0x1b0000000  Already Basename"
        ])
        XCTAssertTrue(sanitized.hasPrefix(header), "the report before Binary Images changed")
    }

    func testRemovingImagePathsLeavesReportWithoutImagesUnchanged() {
        let report = "Fatal Signal: SIGABRT (6)\nCall Stack:\n  0  Shop  0x1  main + 1\n"

        XCTAssertEqual(CrashCatcher.removingImagePaths(from: report), report)
    }

    private func writeReport() throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("crash-report-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }

        let descriptor = open(url.path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        guard descriptor >= 0 else {
            throw XCTSkip("cannot open a temporary file (errno \(errno))")
        }
        CrashCatcher.writeCrashReport(to: descriptor, signal: SIGABRT, info: nil)
        close(descriptor)

        return try String(contentsOf: url, encoding: .utf8)
    }

    private func binaryImageLines(in report: String) throws -> [String] {
        let header = try XCTUnwrap(report.range(of: Self.binaryImagesHeader), "no Binary Images section")
        return report[header.upperBound...]
            .split(separator: "\n")
            .map(String.init)
    }
}
