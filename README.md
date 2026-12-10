# Git Scheduler

A small native macOS app for scheduling git commits and creating branches from a consistent template.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5-orange)

## Features

- **Scheduled commits** — pick changed files, write a message, choose a date and time, and optionally push afterwards.
- **Multiple commits at once** — prepare several drafts, each with its own files, message, and time, then schedule them together.
- **Runs while the app is closed** — every job is a separate `launchd` LaunchAgent. Jobs missed while the Mac was off are marked *overdue* and can be run manually.
- **Branch creation** — build names like `feature/<KEY>-<description>` from any remote branch, with an optional `push -u`.
- **Remote management** — view and edit the `origin` URL of each repository.
- **Localization** — English, Spanish, Italian, and Russian (follows the system language or can be set in Settings).
- Lives in the Dock and in the menu bar.

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools (`xcode-select --install`)
- git

## Build & install

```bash
./build.sh             # builds build/GitScheduler.app (universal: arm64 + x86_64)
./build.sh --install   # also copies it to ~/Applications
./build.sh --dmg       # also creates build/GitScheduler-<version>.dmg
```

The app is ad-hoc signed. On first launch, open it with right-click → **Open** if Gatekeeper complains.

## Usage

1. Open **Settings** and select the folder that contains your repositories.
2. **Branch** — choose a repository, type, ticket key, and description, then pick the base branch.
3. **Commit** — choose a repository, select files, enter a message and time. Use **+** to add more commits, then **Schedule**.
4. **Jobs** — monitor status, run jobs now, cancel them, or open their logs.

A job is skipped if a different branch is checked out at run time. Only the selected files are committed.

## Data

| What | Where |
| --- | --- |
| Jobs & logs | `~/Library/Application Support/GitScheduler/` |
| Launch agents | `~/Library/LaunchAgents/com.artemershov.gitscheduler.job.*.plist` |

## Project layout

```
Sources/
  App.swift           entry point, app model
  Views.swift         SwiftUI views
  Jobs.swift          job storage, LaunchAgent management, job runner
  Git.swift           git process wrapper
  Localization.swift  translations
scripts/make-icon.swift  generates Resources/AppIcon.icns
```
