# Software Engineering Standards

Status: Active baseline
Purpose: Define the engineering standard for the `focilo` repository.
Interpretation rule: This is an operational policy aligned to `ISO/IEC/IEEE 12207`, `ISO/IEC 25010`, `ISO/IEC/IEEE 29119`, `OWASP`, and `WCAG`. It is not a certification claim.

## Scope

- root governance files
- `tauri-app/frontend/`
- `tauri-app/src-tauri/`
- `docs/`

## Repository Baseline

- Architecture: Tauri desktop shell plus React frontend plus Rust runtime plus SQLite persistence
- Product type: local desktop productivity board
- Delivery mode: backward compatible by default and minimal patch by default

## Standards Mapping

### Lifecycle process

- Alignment: `ISO/IEC/IEEE 12207`
- Rule: every material change follows `inspect -> plan -> implement -> verify -> report`

### Product quality

- Alignment: `ISO/IEC 25010`
- Rule: preserve or improve functional suitability, security, operability, reliability, and maintainability

### Testing

- Alignment: `ISO/IEC/IEEE 29119`
- Rule: new behavior requires automated verification where practical; bug fixes require regression coverage

### Security

- Alignment: `OWASP`
- Rule: minimize exposed runtime surfaces, validate all writes, and do not ship broad mutable localhost interfaces without strong justification

### Accessibility

- Alignment: `WCAG`
- Rule: keyboard-usable flows, truthful semantics, visible focus treatment, and explicit overlay behavior are mandatory for user-facing interactions

## Engineering Controls

### Requirements and Traceability

- Every non-trivial change maps to a spec item, documented request, or explicit requirement.
- Documentation must match the current repository state.

### Design and Architecture

- React owns rendering and interaction state.
- Rust owns validation, persistence, and mutations.
- Prefer Tauri command boundaries over localhost HTTP when possible.

### Security

- No hardcoded secrets or credentials.
- No permissive CORS on mutable endpoints in the active baseline.
- `csp: null` requires explicit documented exception and compensating controls.
- Destructive actions require confirmation or undo.

### Testing and Verification

- Frontend:
  - `npm run lint`
  - `npm run build`
- Rust/Tauri:
  - `cargo fmt --check`
  - `cargo clippy --all-targets --all-features -- -D warnings`
  - `cargo test`
- Packaging-sensitive changes:
  - `npm run build` from `tauri-app/`

### Documentation

- Update docs whenever architecture, runtime assumptions, workflow rules, or verification baselines change.
- Do not leave removed architectures documented as if they still exist.

## Completion Gate

Work is complete only when:

- scope is met
- required verification is executed or explicitly deferred by user instruction
- docs are updated if behavior or architecture changed
- residual risks are called out
- no unsupported done claim is made
