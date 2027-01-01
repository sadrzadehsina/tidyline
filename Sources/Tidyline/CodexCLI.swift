import Foundation

struct CodexCLI: Sendable {
    let executable: URL

    static func installed() throws -> Self {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [
            home + "/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
            "/Applications/Codex.app/Contents/Resources/codex"
        ]
        guard let path = paths.first(where: FileManager.default.isExecutableFile) else {
            throw PolishError.missing
        }
        return Self(executable: URL(fileURLWithPath: path))
    }

    func checkLogin() async throws {
        let output = try await run(["login", "status"], timeout: 10)
        guard String(decoding: output, as: UTF8.self).localizedCaseInsensitiveContains("logged in using chatgpt")
        else { throw PolishError.signedOut }
    }

    static func arguments(schema: URL, action: MessageAction) -> [String] {
        arguments(schema: schema, instructions: Polisher.instructions(for: action))
    }

    static func arguments(schema: URL, instructions: String) -> [String] {
        [
            "exec", "--ephemeral", "--ignore-user-config", "--no-read-memories",
            "--no-subagents", "--skip-git-repo-check", "--sandbox", "read-only",
            "--web-search", "disabled", "--disable", "shell_tool", "--disable", "unified_exec",
            "--disable", "apps", "--disable", "plugins", "--disable", "hooks",
            "--disable", "view_image", "--disable", "image_generation",
            "-c", "approval_policy=\"never\"", "-c", "project_doc_max_bytes=0",
            "-c", "developer_instructions=\"\"\"\n" + instructions + "\n\"\"\"",
            "--effort", "low", "--json", "--output-schema", schema.path, "-"
        ]
    }

    func edit(_ draft: Draft, action: MessageAction) async throws -> Data {
        try await request(draft, instructions: Polisher.instructions(for: action), schema: Polisher.schema())
    }

    func request(_ input: some Encodable & Sendable, instructions: String, schema: Data) async throws -> Data {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        let file = folder.appendingPathComponent("revision.json")
        try schema.write(to: file)
        return try await run(Self.arguments(schema: file, instructions: instructions),
                             input: JSONEncoder().encode(input),
                             directory: folder, timeout: 90)
    }

    private struct Event: Decodable {
        struct Item: Decodable {
            let type: String
            let phase: String?
            let text: String?
        }
        let type: String
        let item: Item?
    }

    // Progress and diagnostics can precede the final message on the CLI stream.
    static func decode<Result: Decodable>(_ stream: Data, as type: Result.Type) throws -> Result {
        let decoder = JSONDecoder()
        var final: String?
        var completed = false
        for line in stream.split(separator: 10) {
            guard let event = try? decoder.decode(Event.self, from: line) else { continue }
            switch event.type {
            case "turn.failed": throw CodexCLI.failure(stream)
            case "turn.completed": completed = true
            case "item.completed":
                if let item = event.item, item.type == "agent_message",
                   item.phase == nil || item.phase == "final_answer" { final = item.text }
            default: break
            }
        }
        guard completed, let final,
              let result = try? decoder.decode(type, from: Data(final.utf8))
        else { throw PolishError.incomplete }
        return result
    }

    static func failure(_ data: Data) -> PolishError {
        // Never expose raw CLI logs, which may contain message text.
        let log = String(decoding: data, as: UTF8.self).lowercased()
        if log.contains("usage limit") || log.contains("rate limit") || log.contains("quota") { return .limit }
        if log.contains("not logged in") || log.contains("unauthorized") || log.contains("sign in")
            || log.contains("login required") { return .signedOut }
        if log.contains("unexpected argument") || log.contains("unknown feature") { return .outdated }
        return .failed
    }

    private func run(_ args: [String], input: Data? = nil, directory: URL? = nil,
                     timeout: Int) async throws -> Data {
        let process = Process()
        process.executableURL = executable
        process.arguments = args
        process.currentDirectoryURL = directory ?? FileManager.default.temporaryDirectory
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "OPENAI_API_KEY")
        env.removeValue(forKey: "CODEX_API_KEY")
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env

        let output = Pipe()
        let source = Pipe()
        process.standardOutput = output
        process.standardError = output
        process.standardInput = source
        try Task.checkCancellation()
        // Register before launch so fast exits cannot race a background waitUntilExit run loop.
        let exited = DispatchGroup()
        exited.enter()
        process.terminationHandler = { _ in exited.leave() }
        do { try process.run() } catch { throw PolishError.missing }
        let timer = Task {
            try await Task.sleep(for: .seconds(timeout))
            if process.isRunning { process.terminate() }
        }
        defer { timer.cancel() }
        // Drain output while writing stdin so long messages cannot fill both pipes.
        let data: Data = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().async {
                    let writer = source.fileHandleForWriting
                    defer { try? writer.close() }
                    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
                    if let input { try? writer.write(contentsOf: input) }
                }
                DispatchQueue.global().async {
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    exited.notify(queue: .global()) { continuation.resume(returning: data) }
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        if process.terminationReason == .uncaughtSignal { throw PolishError.timeout }
        if process.terminationStatus != 0 { throw Self.failure(data) }
        return data
    }
}
