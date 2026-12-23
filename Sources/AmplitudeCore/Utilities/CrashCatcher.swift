//
//  CrashCatcher.swift
//  Amplitude-Swift
//
//  Created by Jin Xu on 10/31/25.
//

import Foundation

/// Internal utility to catch crashes and save crash reports to disk.
///
/// `DiagnosticsClient` registers it once remote config enables crash tracking, so registration is
/// asynchronous and its order relative to other crash reporters is not controllable. Handlers that
/// were installed before us are chained. With Firebase Crashlytics (verified with 12.7 and 13.0) both
/// reporters capture signal-delivered crashes such as `abort()` in either order. When Crashlytics
/// registers first on a platform where it handles Mach exceptions (not tvOS), its Mach handler restores
/// the signal handlers it saved at init, so Mach-delivered crashes (EXC_BAD_ACCESS, EXC_BREAKPOINT, ...)
/// reach Crashlytics only.
class CrashCatcher {
    private enum PreviousCrashState {
        case notDetected
        case pending(String?)
        case consumed
    }

    // SIGPIPE is deliberately not handled: it only means a write hit a closed pipe/socket, apps commonly
    // ignore it, and catching it would turn a recoverable EPIPE into a crash.
    private static let fatalSignals: [Int32] = [SIGABRT, SIGILL, SIGSEGV, SIGFPE, SIGBUS, SIGTRAP]
    private static var previousSignalHandlers: [Int32: sigaction] = [:]
    private static var isRegistered = false
    private static let registrationLock = NSLock()
    private static var previousCrashState: PreviousCrashState = .notDetected

    // Pre-allocated for signal-safe access
    private static var crashFilePathBuffer: [CChar] = []
    private static var crashFilePathLength: Int = 0

    private typealias SwiftDemangleFunc = @convention(c) (
        UnsafePointer<CChar>?, Int, UnsafeMutablePointer<CChar>?, UnsafeMutablePointer<Int>?, UInt32
    ) -> UnsafeMutablePointer<CChar>?

    private static var swiftDemangle: SwiftDemangleFunc? = {
        guard let handle = dlopen(nil, RTLD_NOW),
              let sym = dlsym(handle, "swift_demangle") else { return nil }
        return unsafeBitCast(sym, to: SwiftDemangleFunc.self)
    }()

    private static let crashReportFileName = "com.amplitude.crash_report"
    private static let storagePrefix: String = "com.amplitude.crash_report"

    private static let storageDirectory: URL? = {
        guard let baseDirectory = try? Storage.rootDirectoryURL(createIfNeeded: false) else {
            return nil
        }
        return baseDirectory.appendingPathComponent(storagePrefix, isDirectory: true)
    }()

    static func createStorageDirectoryIfNeeded() {
        guard let storageDirectory else { return }
        try? FileManager.default.createDirectory(at: storageDirectory,
                                                 withIntermediateDirectories: true,
                                                 attributes: nil)
    }

    static var crashReportPath: URL? {
        storageDirectory?.appendingPathComponent(crashReportFileName)
    }

    static var didLastRunCrash: Bool {
        registrationLock.lock()
        defer { registrationLock.unlock() }

        materializePreviousCrashIfNeeded()
        switch previousCrashState {
        case .pending, .consumed:
            return true
        case .notDetected:
            return false
        }
    }

    /// Atomically reads and clears the crash report from the previous session.
    /// Only the first caller gets the data; subsequent callers get nil.
    static func consumePreviousCrash() -> String? {
        registrationLock.lock()
        defer { registrationLock.unlock() }

        materializePreviousCrashIfNeeded()

        guard case let .pending(report) = previousCrashState else {
            return nil
        }

        previousCrashState = .consumed
        return report
    }

    /// Resets crash detection state and removes any leftover crash report file.
    static func reset() {
        registrationLock.lock()
        defer { registrationLock.unlock() }
        previousCrashState = .notDetected
        if let path = crashReportPath {
            try? FileManager.default.removeItem(at: path)
        }
    }

    private static func materializePreviousCrashIfNeeded() {
        guard case .notDetected = previousCrashState,
              let crashReportPath = crashReportPath,
              FileManager.default.fileExists(atPath: crashReportPath.path) else {
            return
        }

        let report: String?
        do {
            let data = try Data(contentsOf: crashReportPath)
            let crashReason = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .ascii)
                ?? String(decoding: data, as: UTF8.self)
            report = crashReason.isEmpty ? nil : crashReason
        } catch {
            report = nil
        }

        previousCrashState = .pending(report)
        try? FileManager.default.removeItem(at: crashReportPath)
    }

    /// Older versions wrote full image paths under "Binary Images:". Keeps only each image's basename.
    /// `DiagnosticsClient` applies it to every crash event it uploads.
    static func removingImagePaths(from report: String) -> String {
        guard let header = report.range(of: binaryImagesHeader.description) else {
            return report
        }

        let images = report[header.upperBound...]
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                // Each line is "0x<load address>  <image>".
                guard let separator = line.range(of: "  "),
                      let lastSlash = line[separator.upperBound...].lastIndex(of: "/") else {
                    return String(line)
                }
                return String(line[..<separator.upperBound] + line[line.index(after: lastSlash)...])
            }

        return String(report[..<header.upperBound]) + images.joined(separator: "\n")
    }

    /// Registers signal handlers. Thread-safe. Call once at app launch.
    /// No-op on watchOS where sigaction() is restricted.
    static func register() {
#if !os(watchOS)
        registrationLock.lock()
        defer { registrationLock.unlock() }

        guard !isRegistered else { return }

        createStorageDirectoryIfNeeded()
        if let path = crashReportPath?.path {
            crashFilePathBuffer = Array(path.utf8CString)
            crashFilePathLength = crashFilePathBuffer.count - 1
        }

        registerSignalHandlers()
        isRegistered = true
#endif
    }

    /// No-op on watchOS where sigaction() is restricted.
    static func unregister() {
#if !os(watchOS)
        registrationLock.lock()
        defer { registrationLock.unlock() }

        guard isRegistered else { return }

        for (signal, var action) in previousSignalHandlers {
            sigaction(signal, &action, nil)
        }
        previousSignalHandlers.removeAll()
        isRegistered = false
#endif
    }

    // MARK: - Signal Handlers

    private static func registerSignalHandlers() {
        for signal in fatalSignals {
            var action = sigaction()
            var oldAction = sigaction()

            sigaction(signal, nil, &oldAction)

            // Respect signals the app has chosen to ignore: installing a handler would make the
            // kernel deliver them, and handleSignal terminates the process.
            let oldHandlerPtr = unsafeBitCast(oldAction.__sigaction_u.__sa_handler, to: UInt.self)
            if oldHandlerPtr == unsafeBitCast(SIG_IGN, to: UInt.self) {
                continue
            }
            previousSignalHandlers[signal] = oldAction

            action.__sigaction_u.__sa_sigaction = handleSignal
            action.sa_flags = SA_SIGINFO | SA_ONSTACK
            sigemptyset(&action.sa_mask)
            sigaction(signal, &action, nil)
        }
    }

    private static let handleSignal: @convention(c) (Int32, UnsafeMutablePointer<__siginfo>?, UnsafeMutableRawPointer?) -> Void = { sig, info, context in
        saveSignalCrashReport(sig, info: info)

        // Check if another handler was registered after us
        var currentAction = sigaction()
        sigaction(sig, nil, &currentAction)

        let currentHandler = currentAction.__sigaction_u.__sa_sigaction
        let currentHandlerPtr = unsafeBitCast(currentHandler, to: UInt.self)
        let ourHandlerPtr = unsafeBitCast(handleSignal, to: UInt.self)

        if currentHandler != nil && currentHandlerPtr != ourHandlerPtr {
            currentHandler?(sig, info, context)
        } else {
            // Call previous handler if valid
            let oldHandler = previousSignalHandlers[sig]
            let saHandler = oldHandler?.__sigaction_u.__sa_handler
            let saAction = oldHandler?.__sigaction_u.__sa_sigaction
            let sigDfl = unsafeBitCast(SIG_DFL, to: UInt.self)
            let sigIgn = unsafeBitCast(SIG_IGN, to: UInt.self)

            let actionPtr = unsafeBitCast(saAction, to: UInt.self)
            let handlerPtr = unsafeBitCast(saHandler, to: UInt.self)

            if actionPtr != 0 && actionPtr != sigDfl && actionPtr != sigIgn {
                saAction?(sig, info, context)
            } else if handlerPtr != 0 && handlerPtr != sigDfl && handlerPtr != sigIgn {
                saHandler?(sig)
            }
        }

        resetAndReraise(sig, context: context)
    }

    /// Replaces `SIG_DFL` in `resetAndReraise` so tests can observe the re-raised signal without dying.
    nonisolated(unsafe) static var reraiseDispositionForTesting: sig_t?

    /// Restores the default disposition for `sig` and re-raises it so that, in the common case, it is
    /// delivered only after the current signal handler returns and the interrupted context is restored.
    /// The process then terminates at the original crash site, and Apple's crash report points at the
    /// real crash instead of this handler.
    ///
    /// The kernel blocks `sig` while its handler runs, which alone would keep the re-raised signal pending,
    /// but a chained handler may have unblocked it (Firebase Crashlytics unblocks every signal), so block
    /// it explicitly and send it to this thread only.
    ///
    /// Exceptions:
    /// - If the context we return to keeps `sig` blocked (e.g. the thread was interrupted in `sigsuspend()`),
    ///   or there is no context to tell, a pending signal might never be delivered, so deliver it right away.
    /// - Non-killable GCD worker threads reject `pthread_kill`. A hardware fault that is re-executed on
    ///   return (see `isReplayedOnReturn`) faults again on this thread; anything else is sent to the
    ///   process (as `raise()` would), which can end up terminating on another thread.
    ///
    /// Don't replace this with a plain `return`: a signal sent by `raise()` or `kill()` is not re-delivered,
    /// so the app would keep running. And never return with our handler still installed: a hardware fault
    /// would loop forever.
    static func resetAndReraise(_ sig: Int32, context: UnsafeMutableRawPointer?) {
        var action = sigaction()
        action.__sigaction_u.__sa_handler = reraiseDispositionForTesting ?? SIG_DFL
        sigemptyset(&action.sa_mask)
        action.sa_flags = 0
        sigaction(sig, &action, nil)

        var mask = sigset_t()
        sigemptyset(&mask)
        sigaddset(&mask, sig)

        var canDefer = false
        if let context {
            var restoredMask = context.assumingMemoryBound(to: ucontext_t.self).pointee.uc_sigmask
            canDefer = sigismember(&restoredMask, sig) == 0
        }
        if !canDefer {
            pthread_sigmask(SIG_UNBLOCK, &mask, nil)
            raise(sig)
            return
        }

        pthread_sigmask(SIG_BLOCK, &mask, nil)
        if pthread_kill(pthread_self(), sig) == 0 || isReplayedOnReturn(sig) {
            return
        }
        kill(getpid(), sig)
    }

    /// Whether a hardware-generated `sig` fires again once the handler returns, because the faulting
    /// instruction is re-executed. Not true for x86 `int3` (the PC is already past it), nor for SIGFPE on
    /// arm64, where integer division doesn't trap. Signals sent by `raise()`/`kill()` never fire again,
    /// and nothing in the siginfo tells them apart, so a software SIGSEGV/SIGBUS/SIGILL (or arm64 SIGTRAP)
    /// that lands on a non-killable GCD worker is not re-delivered. That needs every other thread to
    /// block it.
    private static func isReplayedOnReturn(_ sig: Int32) -> Bool {
#if arch(x86_64)
        return sig == SIGSEGV || sig == SIGBUS || sig == SIGILL || sig == SIGFPE
#else
        return sig == SIGSEGV || sig == SIGBUS || sig == SIGILL || sig == SIGTRAP
#endif
    }

    // MARK: - Crash Report Writing

    private static let signalMarkers: [Int32: StaticString] = [
        SIGABRT: "Fatal Signal: SIGABRT",
        SIGILL: "Fatal Signal: SIGILL",
        SIGSEGV: "Fatal Signal: SIGSEGV",
        SIGFPE: "Fatal Signal: SIGFPE",
        SIGBUS: "Fatal Signal: SIGBUS",
        SIGTRAP: "Fatal Signal: SIGTRAP"
    ]
    private static let signalMarkerUNKNOWN: StaticString = "Fatal Signal: UNKNOWN"
    private static let stackTraceHeader: StaticString = "\nCall Stack:\n"
    private static let binaryImagesHeader: StaticString = "\nBinary Images:\n"
    private static let maxStackFrames = 64
    private static let maxBinaryImages = 64
    private static let maxImageNameLength = 255 // NAME_MAX

    private static func saveSignalCrashReport(_ signal: Int32, info: UnsafeMutablePointer<__siginfo>?) {
        guard crashFilePathLength > 0 else { return }

        crashFilePathBuffer.withUnsafeBufferPointer { pathBuffer in
            guard let pathPtr = pathBuffer.baseAddress else { return }

            let fd = open(pathPtr, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
            guard fd >= 0 else { return }

            writeCrashReport(to: fd, signal: signal, info: info)

            fsync(fd)
            close(fd)
        }
    }

    /// Writes the report for `signal` and the calling thread's stack to `descriptor`. Called from the signal handler.
    static func writeCrashReport(to descriptor: Int32, signal: Int32, info: UnsafeMutablePointer<__siginfo>?) {
        let signalMarker = signalMarkers[signal] ?? signalMarkerUNKNOWN

        signalMarker.withUTF8Buffer { _ = write(descriptor, $0.baseAddress, $0.count) }
        writeSignalNumber(fd: descriptor, signal: signal)

        if let info = info?.pointee {
            writeSignalInfo(fd: descriptor, code: info.si_code, address: info.si_addr)
        }

        stackTraceHeader.withUTF8Buffer { _ = write(descriptor, $0.baseAddress, $0.count) }

        var callStack = [UnsafeMutableRawPointer?](repeating: nil, count: maxStackFrames)
        let frameCount = backtrace(&callStack, Int32(maxStackFrames))

        var binaryImages: [(base: UnsafeRawPointer, name: UnsafePointer<CChar>)] = []
        binaryImages.reserveCapacity(maxBinaryImages)

        if frameCount > 0 {
            writeStackFrames(fd: descriptor, frames: &callStack, count: Int(frameCount), binaryImages: &binaryImages)
        }

        if !binaryImages.isEmpty {
            writeBinaryImages(fd: descriptor, images: binaryImages)
        }
    }

    private static func writeStackFrames(fd: Int32, frames: inout [UnsafeMutableRawPointer?], count: Int, binaryImages: inout [(base: UnsafeRawPointer, name: UnsafePointer<CChar>)]) {
        var indexBuffer: [UInt8] = Array(repeating: 0, count: 16)
        var addrBuffer: [UInt8] = Array(repeating: 0, count: 32)
        var offsetBuffer: [UInt8] = Array(repeating: 0, count: 32)

        for i in 0..<count {
            guard let frameAddr = frames[i] else { continue }

            // Frame index
            writeStatic(fd, "  ")
            indexBuffer.withUnsafeMutableBufferPointer { buf in
                let len = formatInt32(Int32(i), buffer: &buf)
                _ = write(fd, buf.baseAddress, len)
            }
            writeStatic(fd, "  ")

            var info = Dl_info()
            let hasInfo = dladdr(frameAddr, &info) != 0

            // Image name + collect for Binary Images section
            if hasInfo, let fname = info.dli_fname {
                if let fbase = info.dli_fbase, binaryImages.count < maxBinaryImages {
                    let basePtr = UnsafeRawPointer(fbase)
                    if !binaryImages.contains(where: { $0.base == basePtr }) {
                        binaryImages.append((base: basePtr, name: fname))
                    }
                }
                writeBasename(fd, fname)
            } else {
                writeStatic(fd, "<unknown>")
            }

            // Address
            writeStatic(fd, "  0x")
            let addr = UInt(bitPattern: frameAddr)
            addrBuffer.withUnsafeMutableBufferPointer { buf in
                let len = formatHex(addr, buffer: &buf)
                _ = write(fd, buf.baseAddress, len)
            }
            writeStatic(fd, "  ")

            // Symbol name + offset
            if hasInfo, let sname = info.dli_sname {
                if let demangled = swiftDemangle?(sname, strlen(sname), nil, nil, 0) {
                    _ = write(fd, demangled, min(strlen(demangled), 200))
                    free(demangled)
                } else {
                    _ = write(fd, sname, min(strlen(sname), 120))
                }

                writeStatic(fd, " + ")
                let offset = addr - UInt(bitPattern: info.dli_saddr)
                offsetBuffer.withUnsafeMutableBufferPointer { buf in
                    let len = formatUInt(offset, buffer: &buf)
                    _ = write(fd, buf.baseAddress, len)
                }
            } else {
                writeStatic(fd, "<unknown>")
            }

            writeStatic(fd, "\n")
        }
    }

    private static func writeBinaryImages(fd: Int32, images: [(base: UnsafeRawPointer, name: UnsafePointer<CChar>)]) {
        var addrBuffer: [UInt8] = Array(repeating: 0, count: 32)

        binaryImagesHeader.withUTF8Buffer { _ = write(fd, $0.baseAddress, $0.count) }

        for image in images {
            writeStatic(fd, "0x")
            addrBuffer.withUnsafeMutableBufferPointer { buf in
                let len = formatHex(UInt(bitPattern: image.base), buffer: &buf)
                _ = write(fd, buf.baseAddress, len)
            }
            writeStatic(fd, "  ")
            // The full image path holds the app container UUID and app name; the basename is enough
            // to match the image to its dSYM.
            writeBasename(fd, image.name, maxLength: maxImageNameLength)
            writeStatic(fd, "\n")
        }
    }

    // MARK: - Signal-Safe Helpers

    private static func writeStatic(_ fd: Int32, _ str: StaticString) {
        str.withUTF8Buffer { _ = write(fd, $0.baseAddress, $0.count) }
    }

    private static func writeBasename(_ fd: Int32, _ path: UnsafePointer<CChar>, maxLength: Int = 40) {
        var lastSlash = path
        var ptr = path
        while ptr.pointee != 0 {
            if ptr.pointee == 0x2F { lastSlash = ptr.advanced(by: 1) }
            ptr = ptr.advanced(by: 1)
        }
        _ = write(fd, lastSlash, min(strlen(lastSlash), maxLength))
    }

    private static func formatUInt(_ value: UInt, buffer: inout UnsafeMutableBufferPointer<UInt8>) -> Int {
        var v = value
        var idx = buffer.count - 1

        if v == 0 {
            buffer[0] = UInt8(ascii: "0")
            return 1
        }

        while v > 0 && idx >= 0 {
            buffer[idx] = UInt8(ascii: "0") + UInt8(v % 10)
            v /= 10
            idx -= 1
        }

        let start = idx + 1
        let len = buffer.count - start
        for i in 0..<len { buffer[i] = buffer[start + i] }
        return len
    }

    private static func writeSignalNumber(fd: Int32, signal: Int32) {
        var numBuffer: [UInt8] = Array(repeating: 0, count: 32)
        writeStatic(fd, " (")
        numBuffer.withUnsafeMutableBufferPointer { buf in
            let len = formatInt32(signal, buffer: &buf)
            _ = write(fd, buf.baseAddress, len)
        }
        writeStatic(fd, ")")
    }

    private static func writeSignalInfo(fd: Int32, code: Int32, address: UnsafeMutableRawPointer?) {
        var codeBuffer: [UInt8] = Array(repeating: 0, count: 32)
        var addrBuffer: [UInt8] = Array(repeating: 0, count: 32)

        writeStatic(fd, " - code: ")
        codeBuffer.withUnsafeMutableBufferPointer { buf in
            let len = formatInt32(code, buffer: &buf)
            _ = write(fd, buf.baseAddress, len)
        }
        writeStatic(fd, ", address: 0x")
        addrBuffer.withUnsafeMutableBufferPointer { buf in
            let len = formatHex(UInt(bitPattern: address), buffer: &buf)
            _ = write(fd, buf.baseAddress, len)
        }
    }

    private static func formatInt32(_ value: Int32, buffer: inout UnsafeMutableBufferPointer<UInt8>) -> Int {
        var v = value
        var isNegative = false
        if v < 0 { isNegative = true; v = -v }

        var idx = buffer.count - 1
        repeat {
            buffer[idx] = UInt8(ascii: "0") + UInt8(v % 10)
            v /= 10
            idx -= 1
        } while v > 0 && idx >= 0

        if isNegative && idx >= 0 {
            buffer[idx] = UInt8(ascii: "-")
            idx -= 1
        }

        let start = idx + 1
        let len = buffer.count - start
        for i in 0..<len { buffer[i] = buffer[start + i] }
        return len
    }

    private static func formatHex(_ value: UInt, buffer: inout UnsafeMutableBufferPointer<UInt8>) -> Int {
        let hexChars: [UInt8] = Array("0123456789abcdef".utf8)

        var v = value
        var idx = buffer.count - 1

        if v == 0 {
            buffer[0] = UInt8(ascii: "0")
            return 1
        }

        while v > 0 && idx >= 0 {
            buffer[idx] = hexChars[Int(v & 0xF)]
            v >>= 4
            idx -= 1
        }

        let start = idx + 1
        let len = buffer.count - start
        for i in 0..<len { buffer[i] = buffer[start + i] }
        return len
    }
}
