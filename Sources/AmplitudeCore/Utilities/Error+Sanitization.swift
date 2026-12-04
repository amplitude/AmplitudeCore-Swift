import Foundation

/// Adopt on an SDK-owned error to supply detail suitable for logs and diagnostics.
/// The description is emitted verbatim. Use audited case names, counts, or a sanitized wrapped error.
@_spi(Internal)
public protocol SanitizableError: Error {
    var sanitizedDescription: String { get }
}

@_spi(Internal)
public extension SanitizableError {
    // A conformance without an override must bypass the dispatch in Error.sanitizedDescription.
    var sanitizedDescription: String { defaultSanitizedDescription }
}

/// Adopt only on SDK-owned, string-backed CodingKeys enums with fixed field names.
/// The sanitizer may log their raw values.
@_spi(Internal)
public protocol LogSafeCodingKey: CodingKey, RawRepresentable where RawValue == String {}

@_spi(Internal)
public extension Error {
    /// A summary suitable for SDK logs and diagnostic metadata.
    var sanitizedDescription: String {
        (self as? any SanitizableError)?.sanitizedDescription ?? defaultSanitizedDescription
    }
}

private extension Error {
    var defaultSanitizedDescription: String {
        let error: any Error = self
        switch error {
        case let EncodingError.invalidValue(_, context):
            return describeCodingError("EncodingError.invalidValue", path: context.codingPath)
        case let DecodingError.dataCorrupted(context):
            return describeCodingError("DecodingError.dataCorrupted", path: context.codingPath)
        case let DecodingError.keyNotFound(key, context):
            return describeCodingError("DecodingError.keyNotFound", path: context.codingPath + [key])
        case let DecodingError.typeMismatch(_, context):
            return describeCodingError("DecodingError.typeMismatch", path: context.codingPath)
        case let DecodingError.valueNotFound(_, context):
            return describeCodingError("DecodingError.valueNotFound", path: context.codingPath)
        default:
            // Bridging an arbitrary Swift error can invoke the host app's CustomNSError getters.
            guard type(of: error) is NSError.Type else {
                return String(describing: type(of: error))
            }
            let nsError = error as NSError
            let domain = nsError.domain
            switch domain {
            case NSURLErrorDomain, NSCocoaErrorDomain, NSPOSIXErrorDomain, NSOSStatusErrorDomain:
                return "\(domain) (\(nsError.code))"
            default:
                // Custom domains can contain host-supplied text.
                return "NSError (\(nsError.code))"
            }
        }
    }
}

private func describeCodingError(_ category: String, path: [CodingKey]) -> String {
    let fields = path.map { ($0 as? any LogSafeCodingKey)?.rawValue }
    guard fields.contains(where: { $0 != nil }) else { return category }
    return "\(category) at " + fields.map { $0 ?? "<key>" }.joined(separator: ".")
}
