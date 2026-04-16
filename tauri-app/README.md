# Focilo Tauri App

Active desktop application for `focilo`.

## Targets

- Windows: `nsis`
- Linux (Debian family): `deb`
- macOS: not targeted

## Runtime Model

- React frontend lives in `frontend/`
- Rust runtime lives in `src-tauri/`
- SQLite database is embedded and initialized locally at startup
- Embedded local API listens on `http://127.0.0.1:18431`

No external Laravel, MySQL, or separate backend process is required for the current app.

## Prerequisites

- Node.js + npm
- Rust toolchain
- Tauri system dependencies for your platform
- On Debian-family Linux, WebKitGTK and other Tauri runtime deps must be installed

## Run (dev)

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm install
npm run dev
```

## Build installers/packages

```bash
cd /mnt/rll/projects/focilo/tauri-app
npm run build
```

Output bundles are generated under `src-tauri/target/release/bundle/`.

## Verification Baseline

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
