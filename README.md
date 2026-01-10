# Rsync Backup App

> This project was generated with [Claude Code](https://claude.ai/code)

A native macOS app for incrementally backing up files to external drives using rsync.

## Features

- **Incremental Backups** - Only copies new or modified files
- **Multiple Source Folders** - Back up from multiple directories in one operation
- **Progress Tracking** - Real-time progress with current file, speed, and percentage
- **Native SwiftUI** - Clean, modern macOS interface

## Requirements

- macOS 15.0 or later

## Installation

### From GitHub Releases

1. Download `RsyncBackupApp.zip` from the [latest release](../../releases/latest)
2. Unzip and drag `Rsync Backup App.app` to your Applications folder
3. On first launch, right-click and select "Open" to bypass Gatekeeper (unsigned app)

### Build from Source

```bash
git clone https://github.com/fgeck/rsync-backup-app.git
cd rsync-backup-app/RsyncBackupApp
xcodebuild -project RsyncBackupApp.xcodeproj -scheme RsyncBackupApp -configuration Release build
```

The built app will be in `~/Library/Developer/Xcode/DerivedData/RsyncBackupApp-*/Build/Products/Release/`

## Usage

1. Launch Rsync Backup App
2. Add source folders (~/Pictures is pre-selected if it exists)
3. Select a destination folder (e.g., external drive)
4. Click "Start Backup"

Each source folder is backed up to a subfolder with the same name in the destination.

## How It Works

PhotoBackup uses macOS's built-in `rsync` with archive mode (`-avh --progress`) to:
- Preserve file permissions, timestamps, and metadata
- Skip files that haven't changed
- Show per-file transfer progress

## License

MIT
