import Foundation

enum BackupStatus: Equatable {
    case idle
    case preparing
    case backingUp
    case completed
    case cancelled
    case error(String)
}

@MainActor
final class BackupManager: ObservableObject {
    @Published private(set) var status: BackupStatus = .idle
    @Published private(set) var overallProgress: Double = 0.0
    @Published private(set) var currentFile: String = ""
    @Published private(set) var speed: String = ""
    @Published private(set) var eta: String = ""
    @Published private(set) var currentSourceIndex: Int = 0
    @Published private(set) var totalSources: Int = 0

    private var process: Process?
    private let progressParser = ProgressParser()
    private var outputBuffer = ""

    var isRunning: Bool {
        switch status {
        case .backingUp, .preparing:
            return true
        default:
            return false
        }
    }

    // MARK: - Public Methods

    func startBackup(sources: [URL], destination: URL) async {
        guard !sources.isEmpty else {
            status = .error("No source directories selected")
            return
        }

        guard validateDestination(destination) else {
            return
        }

        resetProgress()
        status = .preparing
        totalSources = sources.count

        for (index, source) in sources.enumerated() {
            currentSourceIndex = index + 1

            if case .cancelled = status { return }

            let result = await backupSource(source, to: destination)

            switch result {
            case .success:
                continue
            case .cancelled:
                return
            case .failure(let message):
                status = .error(message)
                return
            }
        }

        status = .completed
        overallProgress = 1.0
        currentFile = ""
    }

    func cancel() {
        process?.terminate()
        status = .cancelled
        currentFile = ""
    }

    func reset() {
        status = .idle
        resetProgress()
    }

    // MARK: - Private Methods

    private func resetProgress() {
        overallProgress = 0.0
        currentFile = ""
        speed = ""
        eta = ""
        currentSourceIndex = 0
        totalSources = 0
        outputBuffer = ""
    }

    private func validateDestination(_ destination: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            status = .error("Destination folder does not exist")
            return false
        }

        guard FileManager.default.isWritableFile(atPath: destination.path) else {
            status = .error("Destination folder is not writable")
            return false
        }

        return true
    }

    private enum BackupResult {
        case success
        case cancelled
        case failure(String)
    }

    private func backupSource(_ source: URL, to destination: URL) async -> BackupResult {
        let sourceName = source.lastPathComponent
        let destPath = destination.appendingPathComponent(sourceName)

        do {
            try FileManager.default.createDirectory(at: destPath, withIntermediateDirectories: true)
        } catch {
            return .failure("Failed to create destination directory: \(error.localizedDescription)")
        }

        return await runRsync(source: source, destination: destPath)
    }

    private func runRsync(source: URL, destination: URL) async -> BackupResult {
        await withCheckedContinuation { continuation in
            status = .backingUp

            let process = Process()
            self.process = process

            process.executableURL = URL(fileURLWithPath: "/usr/bin/rsync")
            process.arguments = [
                "-avh",
                "--progress",
                source.path.trailingSlash,
                destination.path.trailingSlash
            ]

            let outputPipe = Pipe()
            let errorPipe = Pipe()

            process.standardOutput = outputPipe
            process.standardError = errorPipe

            setupOutputHandler(outputPipe)
            setupErrorHandler(errorPipe)
            setupTerminationHandler(process, outputPipe: outputPipe, errorPipe: errorPipe, continuation: continuation)

            do {
                try process.run()
            } catch {
                continuation.resume(returning: .failure("Failed to start rsync: \(error.localizedDescription)"))
            }
        }
    }

    private func setupOutputHandler(_ pipe: Pipe) {
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let output = String(data: data, encoding: .utf8) else { return }

            Task { @MainActor [weak self] in
                self?.processOutput(output)
            }
        }
    }

    private func setupErrorHandler(_ pipe: Pipe) {
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if let error = String(data: data, encoding: .utf8), !error.isEmpty {
                print("rsync stderr: \(error)")
            }
        }
    }

    private func setupTerminationHandler(
        _ process: Process,
        outputPipe: Pipe,
        errorPipe: Pipe,
        continuation: CheckedContinuation<BackupResult, Never>
    ) {
        process.terminationHandler = { [weak self] process in
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil

            Task { @MainActor [weak self] in
                let result = self?.handleTermination(exitCode: process.terminationStatus) ?? .failure("Unknown error")
                continuation.resume(returning: result)
            }
        }
    }

    private func handleTermination(exitCode: Int32) -> BackupResult {
        switch exitCode {
        case 0:
            return .success
        case 9, 15:
            // SIGKILL or SIGTERM - cancelled by user
            status = .cancelled
            return .cancelled
        default:
            return .failure("rsync failed with exit code \(exitCode)")
        }
    }

    private func processOutput(_ output: String) {
        outputBuffer += output

        // Process newline-separated lines
        while let newlineIndex = outputBuffer.firstIndex(of: "\n") {
            let line = String(outputBuffer[..<newlineIndex])
            outputBuffer = String(outputBuffer[outputBuffer.index(after: newlineIndex)...])
            processLine(line)
        }

        // Process carriage return separated lines (rsync progress updates)
        let lines = outputBuffer.components(separatedBy: "\r")
        if lines.count > 1 {
            lines.dropLast().forEach { processLine($0) }
            outputBuffer = lines.last ?? ""
        }
    }

    private func processLine(_ line: String) {
        if let progress = progressParser.parseProgress(line: line) {
            overallProgress = Double(progress.percentage) / 100.0
            speed = progress.speed
            eta = progress.eta
        }

        if let fileName = progressParser.parseFileName(line: line) {
            currentFile = fileName
        }
    }
}

// MARK: - String Extension

private extension String {
    var trailingSlash: String {
        hasSuffix("/") ? self : self + "/"
    }
}
