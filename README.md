# Focilo

`focilo` is a local-first productivity app built with Tauri, Rust, React, SQLite, and Flutter. The repository contains the original desktop target under `tauri-app/` and a mobile target under `flutter_app/`.

## Stack

- Desktop shell: Tauri v2
- Mobile shell: Flutter/Dart
- Runtime: Rust
- Frontend: React 19 + TypeScript + Vite 7
- Local storage: SQLite via `rusqlite` on desktop and Drift on mobile
- Package targets: Windows (`nsis`), Debian-family Linux (`deb`), Android, and iOS

## Repository Structure

- `tauri-app/`: active desktop application
- `flutter_app/`: mobile Flutter/Dart application
- `assets/`: project assets and icons
- `docs/`: repository governance and continuity docs
- `project.spec.yaml`: project execution contract
- `BUILD_SPEC.md`: implementation baseline and remediation requirements
- `WORKLOG.md`: persistent continuity log

## Current Runtime Shape

- The frontend runs inside the Tauri shell.
- Rust initializes the SQLite database in the local app data directory.
- Rust starts an embedded local API on `127.0.0.1:18431`.
- The frontend currently uses that local API for:
  - `GET /api/v1/dashboard`
  - `POST /api/v1/tasks`
  - `PATCH /api/v1/tasks/{id}`
  - `DELETE /api/v1/tasks/{id}`

## Mobile Target

- The new mobile-first rewrite lives under `flutter_app/`.
- It is a Flutter/Dart app with Material 3 UI, a task board, and a focus timer.
- The mobile app now uses local SQLite persistence through Drift so tasks and focus sessions survive app restarts.

## Local Development

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm install
npm run dev
```

```bash
cd /mnt/rll/projects/focilo/flutter_app
flutter pub get
flutter run
```

## Build

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm run build
```

```bash
cd /mnt/rll/projects/focilo/flutter_app
flutter build apk
```

Build artifacts are written under `tauri-app/src-tauri/target/release/bundle/`.

## Verification Commands

These are the baseline checks for implementation work:

```bash
cd /mnt/rll/projects/focilo/tauri-app/frontend
npm run lint
npm run build
```

```bash
cd /mnt/rll/projects/focilo/tauri-app/src-tauri
cargo fmt --check
cargo clippy --all-targets --all-features -- -D warnings
cargo test
```

## Current Known Gaps

- the desktop baseline in `tauri-app/` still carries the original runtime/security work that the build spec tracks
- the Flutter mobile app still needs full verification on device and emulator targets
- automated CI is not yet present in this checkout

## Governance Docs

- [BUILD_SPEC.md](/mnt/rll/projects/focilo/BUILD_SPEC.md)
- [project.spec.yaml](/mnt/rll/projects/focilo/project.spec.yaml)
- [docs/master-prompt-integration.md](/mnt/rll/projects/focilo/docs/master-prompt-integration.md)
- [docs/software-engineering-standards.md](/mnt/rll/projects/focilo/docs/software-engineering-standards.md)
- [docs/continuity.md](/mnt/rll/projects/focilo/docs/continuity.md)
