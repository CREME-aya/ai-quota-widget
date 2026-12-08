import Foundation
import Darwin

public struct CommandOutput {
    public let stdout: Data
    public let status: Int32
}

public enum ProcessRunner {
    public static func run(executable: String, arguments: [String], input: Data? = nil, timeout: TimeInterval = 30, responseID: Int? = nil) throws -> CommandOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        // GUI起動時のカレントディレクトリ（/等）にCLIが作業領域を作らないようにする。
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        environment["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (environment["PATH"] ?? "")
        process.environment = environment
        let output = Pipe(), errors = Pipe(), stdin = Pipe()
        process.standardOutput = output; process.standardError = errors; process.standardInput = stdin
        let buffer = OutputBuffer(responseID: responseID)
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { buffer.markEOF() } else { buffer.append(data) }
        }
        // CLIの診断には認証情報が含まれ得るため、蓄積・UI表示はしない。
        errors.fileHandleForReading.readabilityHandler = { handle in _ = handle.availableData }
        defer {
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            try? stdin.fileHandleForWriting.close()
        }
        try process.run()
        let processID = process.processIdentifier
        let ownsProcessGroup = getpgid(processID) == processID
        if let input { try stdin.fileHandleForWriting.write(contentsOf: input) }
        if responseID == nil { try stdin.fileHandleForWriting.close() }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && !buffer.isFinished && !buffer.isTooLarge && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.025)
        }
        let didTimeout = process.isRunning && !buffer.isFinished && !buffer.isTooLarge
        if process.isRunning {
            process.terminate()
            let stopDeadline = Date().addingTimeInterval(0.5)
            while process.isRunning && Date() < stopDeadline { Thread.sleep(forTimeInterval: 0.01) }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        process.waitUntilExit()
        if ownsProcessGroup { kill(-processID, SIGKILL) }
        // 子がpipeを継承していてもEOFを無期限に待たない。
        let drainDeadline = Date().addingTimeInterval(0.15)
        while !buffer.hasEOF && Date() < drainDeadline { Thread.sleep(forTimeInterval: 0.005) }
        output.fileHandleForReading.readabilityHandler = nil
        try? output.fileHandleForReading.close()
        if buffer.isTooLarge { throw QuotaError.message("コマンドの応答が大きすぎます") }
        if didTimeout { throw QuotaError.message("取得がタイムアウトしました") }
        if let responseID {
            guard let response = buffer.response(id: responseID) else { throw QuotaError.message("Codexから残量の応答がありません。CLIのログインを確認してください") }
            let object = try QuotaParser.object(response)
            if object["error"] != nil { throw QuotaError.message("Codexの残量取得に失敗しました。ChatGPTでのログインを確認してください") }
            return CommandOutput(stdout: response, status: 0)
        }
        guard process.terminationStatus == 0 else {
            throw QuotaError.message("コマンドが終了コード\(process.terminationStatus)で失敗しました。CLIのログイン・接続を確認してください")
        }
        return CommandOutput(stdout: buffer.data, status: process.terminationStatus)
    }
}

private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()
    private let responseID: Int?
    private var finished = false
    private var tooLarge = false
    private var eof = false
    init(responseID: Int?) { self.responseID = responseID }
    var data: Data { lock.withLock { storage } }
    var isFinished: Bool { lock.withLock { finished } }
    var isTooLarge: Bool { lock.withLock { tooLarge } }
    var hasEOF: Bool { lock.withLock { eof } }
    func markEOF() { lock.withLock { eof = true } }
    func append(_ chunk: Data) {
        lock.withLock {
            guard !tooLarge else { return }
            guard storage.count + chunk.count <= 2_097_152 else { tooLarge = true; return }
            storage.append(chunk)
            if let responseID { finished = findResponse(in: storage, id: responseID) != nil }
        }
    }
    func response(id: Int) -> Data? { lock.withLock { findResponse(in: storage, id: id) } }
    private func findResponse(in data: Data, id: Int) -> Data? {
        for line in data.split(separator: 10) {
            if let value = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
               (value["id"] as? Int) == id { return Data(line) }
        }
        return nil
    }
}
