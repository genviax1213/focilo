# Focilo

`focilo` is a local-first desktop productivity app built with Tauri, Rust, React, and SQLite. The current repository contains a single desktop target under `tauri-app/` with an embedded local API and local persistence in the app data directory.

## Stack

- Desktop shell: Tauri v2
- Runtime: Rust
- Frontend: React 19 + TypeScript + Vite 7
- Local storage: SQLite via `rusqlite`
- Package targets: Windows (`nsis`) and Debian-family Linux (`deb`)

## Repository Structure

- `tauri-app/`: active desktop application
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

## Local Development

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm install
npm run dev
```

## Build

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm run build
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

- focus-session minutes are not yet persisted from the timer UI
- completed tasks do not yet transition into the `Shipped` list automatically
- the task composer still needs full modal-grade behavior
- destructive deletion still needs confirmation or undo
- automated CI is not yet present in this checkout

## Governance Docs

- [BUILD_SPEC.md](/mnt/rll/projects/focilo/BUILD_SPEC.md)
- [project.spec.yaml](/mnt/rll/projects/focilo/project.spec.yaml)
- [docs/master-prompt-integration.md](/mnt/rll/projects/focilo/docs/master-prompt-integration.md)
- [docs/software-engineering-standards.md](/mnt/rll/projects/focilo/docs/software-engineering-standards.md)
- [docs/continuity.md](/mnt/rll/projects/focilo/docs/continuity.md)
