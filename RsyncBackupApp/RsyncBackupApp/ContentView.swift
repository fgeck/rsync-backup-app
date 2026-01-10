import SwiftUI

struct ContentView: View {
    @StateObject private var backupManager = BackupManager()
    @State private var sourceFolders: [URL] = []
    @State private var destinationFolder: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Rsync Backup")
                .font(.title)
                .fontWeight(.bold)

            sourceSection
            destinationSection
            progressSection
            actionButtons
        }
        .padding(20)
        .frame(minWidth: 500, minHeight: 450)
        .onAppear(perform: loadDefaultSource)
    }

    // MARK: - View Components

    private var sourceSection: some View {
        GroupBox("Source Directories") {
            VStack(alignment: .leading, spacing: 10) {
                if sourceFolders.isEmpty {
                    Text("No folders selected")
                        .foregroundStyle(.secondary)
                        .italic()
                } else {
                    sourceList
                }
                sourceButtons
            }
            .padding(.vertical, 5)
        }
    }

    private var sourceList: some View {
        List {
            ForEach(Array(sourceFolders.enumerated()), id: \.element) { index, folder in
                HStack {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(.blue)
                    Text(folder.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button {
                        removeSourceFolder(at: index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(backupManager.isRunning)
                    .help("Remove this folder")
                }
            }
            .onDelete(perform: removeSourceFolders)
        }
        .frame(height: min(CGFloat(sourceFolders.count) * 30 + 20, 150))
    }

    private var sourceButtons: some View {
        HStack {
            Button(action: selectSourceFolder) {
                Label("Add Folder", systemImage: "plus")
            }
            .disabled(backupManager.isRunning)

            if !sourceFolders.isEmpty {
                Button(action: { sourceFolders.removeAll() }) {
                    Label("Clear All", systemImage: "trash")
                }
                .disabled(backupManager.isRunning)
            }
        }
    }

    private var destinationSection: some View {
        GroupBox("Destination") {
            HStack {
                if let destination = destinationFolder {
                    Image(systemName: "externaldrive.fill")
                        .foregroundStyle(.green)
                    Text(destination.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("No destination selected")
                        .foregroundStyle(.secondary)
                        .italic()
                }

                Spacer()

                Button("Select Folder...") {
                    selectDestinationFolder()
                }
                .disabled(backupManager.isRunning)
            }
            .padding(.vertical, 5)
        }
    }

    private var progressSection: some View {
        GroupBox("Progress") {
            VStack(alignment: .leading, spacing: 10) {
                statusRow
                ProgressView(value: backupManager.overallProgress)
                    .progressViewStyle(.linear)
                progressDetails
                currentFileRow
            }
            .padding(.vertical, 5)
        }
    }

    private var statusRow: some View {
        HStack {
            statusIcon
            Text(statusText)
                .fontWeight(.medium)
            Spacer()
            if backupManager.totalSources > 1 {
                Text("Source \(backupManager.currentSourceIndex)/\(backupManager.totalSources)")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var progressDetails: some View {
        HStack {
            Text("\(Int(backupManager.overallProgress * 100))%")
                .monospacedDigit()

            Spacer()

            if !backupManager.speed.isEmpty {
                Text(backupManager.speed)
                    .foregroundStyle(.secondary)
            }

            if !backupManager.eta.isEmpty {
                Text("ETA: \(backupManager.eta)")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }

    @ViewBuilder
    private var currentFileRow: some View {
        if !backupManager.currentFile.isEmpty {
            HStack {
                Text("Copying:")
                    .foregroundStyle(.secondary)
                Text(backupManager.currentFile)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.caption)
        }
    }

    private var actionButtons: some View {
        HStack {
            Spacer()

            if backupManager.isRunning {
                Button("Cancel") {
                    backupManager.cancel()
                }
                .keyboardShortcut(.escape)
            } else {
                if shouldShowReset {
                    Button("Reset") {
                        backupManager.reset()
                    }
                }

                Button("Start Backup") {
                    startBackup()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canStartBackup)
                .buttonStyle(.borderedProminent)
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch backupManager.status {
        case .idle:
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
        case .preparing:
            ProgressView()
                .scaleEffect(0.5)
                .frame(width: 16, height: 16)
        case .backingUp:
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundStyle(.blue)
                .symbolEffect(.rotate)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .cancelled:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.orange)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        }
    }

    // MARK: - Computed Properties

    private var canStartBackup: Bool {
        !sourceFolders.isEmpty && destinationFolder != nil && !backupManager.isRunning
    }

    private var shouldShowReset: Bool {
        switch backupManager.status {
        case .completed, .error, .cancelled:
            return true
        default:
            return false
        }
    }

    private var statusText: String {
        switch backupManager.status {
        case .idle:
            return "Ready"
        case .preparing:
            return "Preparing..."
        case .backingUp:
            return "Backing up..."
        case .completed:
            return "Backup Complete"
        case .cancelled:
            return "Cancelled"
        case .error(let message):
            return "Error: \(message)"
        }
    }

    // MARK: - Actions

    private func loadDefaultSource() {
        let picturesURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
        if FileManager.default.fileExists(atPath: picturesURL.path), sourceFolders.isEmpty {
            sourceFolders = [picturesURL]
        }
    }

    private func selectSourceFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Select folders to backup"
        panel.prompt = "Add"

        guard panel.runModal() == .OK else { return }

        for url in panel.urls where !sourceFolders.contains(url) {
            sourceFolders.append(url)
        }
    }

    private func selectDestinationFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = "Select backup destination"
        panel.prompt = "Select"

        guard panel.runModal() == .OK else { return }
        destinationFolder = panel.url
    }

    private func removeSourceFolders(at offsets: IndexSet) {
        sourceFolders.remove(atOffsets: offsets)
    }

    private func removeSourceFolder(at index: Int) {
        guard index >= 0 && index < sourceFolders.count else { return }
        sourceFolders.remove(at: index)
    }

    private func startBackup() {
        guard let destination = destinationFolder else { return }

        Task {
            await backupManager.startBackup(sources: sourceFolders, destination: destination)
        }
    }
}

#Preview {
    ContentView()
}
