import XCTest
@_spi(Internal) @testable import AmplitudeCore

final class ErrorSanitizationTests: XCTestCase {
    func testUnknownPathsKeepOnlyTheCategory() {
        let key = TestKey.field
        let context = DecodingError.Context(codingPath: [key], debugDescription: "private-detail")
        let cases: [(Error, String)] = [
            (EncodingError.invalidValue("private-value", .init(codingPath: [key], debugDescription: "private-detail")),
             "EncodingError.invalidValue"),
            (DecodingError.dataCorrupted(context), "DecodingError.dataCorrupted"),
            (DecodingError.keyNotFound(key, context), "DecodingError.keyNotFound"),
            (DecodingError.typeMismatch(String.self, context), "DecodingError.typeMismatch"),
            (DecodingError.valueNotFound(String.self, context), "DecodingError.valueNotFound")
        ]
        for (error, category) in cases {
            XCTAssertEqual(error.sanitizedDescription, category)
        }
    }

    func testEncodingErrorUsesModelFieldsWithoutInspectingOtherKeys() {
        let context = EncodingError.Context(codingPath: [OpaqueKey(), Entry.CodingKeys.time],
                                            debugDescription: "private-detail")
        let error = EncodingError.invalidValue("private-value", context)
        XCTAssertEqual(error.sanitizedDescription,
                       "EncodingError.invalidValue at <key>.timestamp_ms")
    }

    func testDecoderMasksDictionaryKeysAndIndicesAndIncludesMissingField() {
        for key in ["private-id", "123", "timestamp_ms"] {
            let data = Data(#"{"entries":{"\#(key)":[{}]}}"#.utf8)
            XCTAssertThrowsError(try JSONDecoder().decode(Group.self, from: data)) { error in
                XCTAssertEqual(error.sanitizedDescription,
                               "DecodingError.keyNotFound at entries.<key>.<key>.timestamp_ms")
            }
        }
    }

    func testSynthesizedKeysAreOmitted() {
        XCTAssertThrowsError(try JSONEncoder().encode(WriteOnly(count: .nan))) { error in
            XCTAssertEqual(error.sanitizedDescription, "EncodingError.invalidValue")
        }
    }

    func testCoreEventsReportTheirExplicitWireKeys() {
        let emptyObject = Data("{}".utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(DiagnosticsEvent.self, from: emptyObject)) { error in
            XCTAssertEqual(error.sanitizedDescription, "DecodingError.keyNotFound at event_name")
        }
        XCTAssertThrowsError(try JSONDecoder().decode(AnalyticsEventSnapshot.self, from: emptyObject)) { error in
            XCTAssertEqual(error.sanitizedDescription, "DecodingError.keyNotFound at event_type")
        }
    }

    func testSharedDynamicKeysRemainPrivate() {
        let data = Data(#"{"timestamp_ms":"private-value"}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode([String: Int].self, from: data)) { error in
            XCTAssertEqual(error.sanitizedDescription, "DecodingError.typeMismatch")
        }

        let error = DecodingError.dataCorrupted(.init(codingPath: [JSONCodingKeys("private-name"), OpaqueKey()],
                                                     debugDescription: "private-detail"))
        XCTAssertEqual(error.sanitizedDescription, "DecodingError.dataCorrupted")
    }

    func testOwnedErrorsExposeTheirAuditedDescriptionThroughError() {
        let invalidVersion = VersionError.invalidVersionString("private-version")
        XCTAssertEqual(invalidVersion.sanitizedDescription, "VersionError: invalidVersionString")
        XCTAssertEqual((invalidVersion as any Error).sanitizedDescription, "VersionError: invalidVersionString")

        if #available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *) {
            let error: any Error = RemoteConfigClient.RemoteConfigError.invalidApiKey
            XCTAssertEqual(error.sanitizedDescription, "RemoteConfigError: invalidApiKey")
        }
    }

    func testConformerWithoutOverrideUsesTheDefaultThroughError() {
        enum Defaulted: SanitizableError { case failure(String) }
        let error = Defaulted.failure("private-value")
        XCTAssertEqual(error.sanitizedDescription, "Defaulted")
        XCTAssertEqual((error as any Error).sanitizedDescription, "Defaulted")
    }

    func testFoundationErrorsKeepDomainAndCode() {
        XCTAssertEqual(URLError(.timedOut).sanitizedDescription, "\(NSURLErrorDomain) (-1001)")
        let cases: [(Error, String)] = [
            (URLError(.timedOut), "\(NSURLErrorDomain) (-1001)"),
            (CocoaError(.fileReadNoSuchFile), "\(NSCocoaErrorDomain) (260)"),
            (POSIXError(.EACCES), "\(NSPOSIXErrorDomain) (13)"),
            (NSError(domain: NSOSStatusErrorDomain, code: -50), "\(NSOSStatusErrorDomain) (-50)")
        ]
        for (error, expected) in cases {
            XCTAssertEqual(error.sanitizedDescription, expected)
        }
    }

    func testCustomNSErrorDomainAndUserInfoAreOmitted() {
        let error = NSError(domain: "private-domain", code: 42, userInfo: [NSLocalizedDescriptionKey: "private-text"])
        XCTAssertEqual(error.sanitizedDescription, "NSError (42)")
    }

    func testSwiftErrorKeepsOnlyItsTypeWithoutBridging() {
        let error = HostError.invalid("private-value")
        XCTAssertEqual(error.sanitizedDescription, "HostError")
        XCTAssertEqual((error as any Error).sanitizedDescription, "HostError")
    }
}

private enum TestKey: String, CodingKey {
    case field = "entries"
}

private struct Group: Decodable {
    let entries: [String: [Entry]]
    private enum CodingKeys: String, LogSafeCodingKey { case entries }
}

private struct Entry: Decodable {
    let time: Double
    enum CodingKeys: String, LogSafeCodingKey { case time = "timestamp_ms" }
}

private struct WriteOnly: Encodable {
    let count: Double
}

private struct OpaqueKey: CodingKey {
    init() {}
    init?(stringValue: String) { return nil }
    init?(intValue: Int) { return nil }
    var stringValue: String { XCTFail("Read a dynamic field name"); return "" }
    var intValue: Int? { XCTFail("Read a dynamic index"); return nil }
}

private enum HostError: CustomNSError, CustomStringConvertible {
    case invalid(String)

    var description: String { XCTFail("Formatted the original error"); return "" }
    static var errorDomain: String { XCTFail("Read errorDomain"); return "" }
    var errorCode: Int { XCTFail("Read errorCode"); return 0 }
    var errorUserInfo: [String: Any] { XCTFail("Read errorUserInfo"); return [:] }
}
