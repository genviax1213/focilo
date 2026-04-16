# Continuity

Status date: 2026-03-11
Project: `focilo`

## Current Repo Reality

- Active codebase is a Tauri desktop app under `tauri-app/`
- Frontend lives in `tauri-app/frontend/`
- Rust runtime and embedded API live in `tauri-app/src-tauri/`
- Persistence is SQLite in the app-local data directory
- Root README is stale and does not fully match this checkout

## Current Documentation Baseline

- `project.spec.yaml` defines operating constraints and verification expectations
- `BUILD_SPEC.md` defines product scope, requirements, and recommended remediation order
- `docs/software-engineering-standards.md` defines the repository control baseline

## Verification Baseline

Use these commands for implementation work:

- `cd tauri-app/frontend && npm run lint`
- `cd tauri-app/frontend && npm run build`
- `cd tauri-app/src-tauri && cargo fmt --check`
- `cd tauri-app/src-tauri && cargo clippy --all-targets --all-features -- -D warnings`
- `cd tauri-app/src-tauri && cargo test`
- `cd tauri-app && npm run build`

## Current Priority Order

1. runtime hardening for local API exposure and CSP
2. startup failure handling
3. workflow truthfulness for `Shipped` and focus-session persistence
4. modal/delete UX hardening
5. documentation correction
6. test and CI baseline

## Recommended Next Step

Implement the runtime hardening slice first:

- remove or reduce mutable localhost HTTP exposure
- define a real CSP
- surface boot-time failures explicitly

Then update workflow correctness and add regression tests.
