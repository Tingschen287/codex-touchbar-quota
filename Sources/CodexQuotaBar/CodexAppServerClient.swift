import Foundation

enum CodexAppServerError: Error, LocalizedError {
    case launchFailed
    case stdinUnavailable
    case stdoutUnavailable
    case invalidResponse
    case disconnected
    case shutdown
    case rpcError(String)

    var errorDescription: String? {
        switch self {
        case .launchFailed:
            return "无法启动 Codex app-server。"
        case .stdinUnavailable:
            return "Codex app-server stdin 不可用。"
        case .stdoutUnavailable:
            return "Codex app-server stdout 不可用。"
        case .invalidResponse:
            return "Codex app-server 返回了无法解析的响应。"
        case .disconnected:
            return "Codex app-server 已断开。"
        case .shutdown:
            return "Codex app-server 已关闭。"
        case .rpcError(let message):
            return message
        }
    }
}

final class CodexAppServerClient: RateLimitClient {
    private let executablePaths = [
        "/Applications/Codex.app/Contents/Resources/codex",
        "/usr/local/lib/node_modules/@openai/codex/node_modules/@openai/codex-darwin-x64/vendor/x86_64-apple-darwin/bin/codex",
        "/usr/local/bin/codex",
        "/opt/homebrew/bin/codex"
    ]
    private let queue = DispatchQueue(label: "local.codex.quota.appserver")
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var nextID = 1
    private var pending: [Int: (Result<Any, Error>) -> Void] = [:]
    private var buffer = Data()
    private var stderrBuffer = Data()
    private var initialized = false

    func readRateLimits(completion: @escaping (Result<Any, Error>) -> Void) {
        ensureInitialized { [weak self] result in
            switch result {
            case .success:
                self?.send(method: "account/rateLimits/read", completion: completion)
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    func shutdown() {
        queue.async {
            self.failPendingAndReset(error: CodexAppServerError.shutdown, terminate: true)
        }
    }

    private func send(method: String, params: Any? = nil, completion: @escaping (Result<Any, Error>) -> Void) {
        queue.async {
            do {
                try self.ensureRunning()
                let id = self.nextID
                self.nextID += 1
                var request: [String: Any] = [
                    "jsonrpc": "2.0",
                    "id": id,
                    "method": method
                ]
                if let params {
                    request["params"] = params
                }
                let data = try JSONSerialization.data(withJSONObject: request)
                guard let newline = "\n".data(using: .utf8) else { throw CodexAppServerError.invalidResponse }
                guard let input = self.input else { throw CodexAppServerError.stdinUnavailable }
                self.pending[id] = completion
                input.write(data)
                input.write(newline)
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }

    private func ensureInitialized(completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async {
            if self.initialized {
                DispatchQueue.main.async {
                    completion(.success(()))
                }
                return
            }

            let params: [String: Any] = [
                "clientInfo": [
                    "name": "Codex Quota Bar",
                    "version": "1.0"
                ],
                "capabilities": [:]
            ]

            self.sendOnQueue(method: "initialize", params: params) { result in
                switch result {
                case .success:
                    self.queue.async {
                        self.initialized = true
                        DispatchQueue.main.async {
                            completion(.success(()))
                        }
                    }
                case .failure(let error):
                    DispatchQueue.main.async {
                        completion(.failure(error))
                    }
                }
            }
        }
    }

    private func sendOnQueue(method: String, params: Any? = nil, completion: @escaping (Result<Any, Error>) -> Void) {
        do {
            try ensureRunning()
            let id = nextID
            nextID += 1
            var request: [String: Any] = [
                "id": id,
                "method": method
            ]
            if let params {
                request["params"] = params
            }
            let data = try JSONSerialization.data(withJSONObject: request)
            guard let newline = "\n".data(using: .utf8) else { throw CodexAppServerError.invalidResponse }
            guard let input = input else { throw CodexAppServerError.stdinUnavailable }
            pending[id] = completion
            input.write(data)
            input.write(newline)
        } catch {
            DispatchQueue.main.async {
                completion(.failure(error))
            }
        }
    }

    private func ensureRunning() throws {
        if let process, process.isRunning {
            return
        }

        let process = Process()
        process.executableURL = try resolveExecutableURL()
        process.arguments = ["app-server", "--listen", "stdio://"]
        var environment = ProcessInfo.processInfo.environment
        let currentPath = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = "/usr/local/bin:/opt/homebrew/bin:\(currentPath)"
        process.environment = environment

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.terminationHandler = { [weak self] _ in
            self?.queue.async {
                self?.failPendingAndReset(error: CodexAppServerError.disconnected, terminate: false)
            }
        }

        do {
            try process.run()
        } catch {
            throw CodexAppServerError.launchFailed
        }

        self.process = process
        self.input = stdinPipe.fileHandleForWriting
        self.output = stdoutPipe.fileHandleForReading
        self.initialized = false
        stderrPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.queue.async {
                self?.stderrBuffer.append(data)
                if self?.stderrBuffer.count ?? 0 > 4096 {
                    self?.stderrBuffer.removeFirst((self?.stderrBuffer.count ?? 0) - 4096)
                }
            }
        }
        self.output?.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            self?.queue.async {
                guard !data.isEmpty else {
                    self?.failPendingAndReset(error: self?.disconnectError() ?? CodexAppServerError.disconnected, terminate: false)
                    return
                }
                self?.consume(data)
            }
        }
    }

    private func resolveExecutableURL() throws -> URL {
        for path in executablePaths where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        throw CodexAppServerError.launchFailed
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newlineRange = buffer.firstRange(of: Data([0x0A])) {
            let line = buffer.subdata(in: buffer.startIndex..<newlineRange.lowerBound)
            buffer.removeSubrange(buffer.startIndex...newlineRange.lowerBound)
            handleLine(line)
        }
    }

    private func handleLine(_ line: Data) {
        guard !line.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any]
        else {
            failPendingAndReset(error: CodexAppServerError.invalidResponse, terminate: true)
            return
        }

        guard let id = object["id"] as? Int else {
            return
        }

        guard let completion = pending.removeValue(forKey: id) else {
            return
        }

        if let error = object["error"] as? [String: Any] {
            let message = (error["message"] as? String) ?? "Codex JSON-RPC error."
            DispatchQueue.main.async {
                completion(.failure(CodexAppServerError.rpcError(message)))
            }
            return
        }

        guard let result = object["result"] else {
            DispatchQueue.main.async {
                completion(.failure(CodexAppServerError.invalidResponse))
            }
            return
        }

        DispatchQueue.main.async {
            completion(.success(result))
        }
    }

    private func failPendingAndReset(error: Error, terminate: Bool) {
        output?.readabilityHandler = nil

        let completions = Array(pending.values)
        pending.removeAll()
        buffer.removeAll()
        initialized = false
        stderrBuffer.removeAll()

        let currentProcess = process
        process = nil
        input = nil
        output = nil

        if terminate, let currentProcess, currentProcess.isRunning {
            currentProcess.terminate()
        }

        for completion in completions {
            DispatchQueue.main.async {
                completion(.failure(error))
            }
        }
    }

    private func disconnectError() -> Error {
        guard !stderrBuffer.isEmpty,
              let message = String(data: stderrBuffer, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty
        else {
            return CodexAppServerError.disconnected
        }
        return CodexAppServerError.rpcError(message)
    }
}
