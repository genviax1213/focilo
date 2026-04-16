# BUILD_SPEC

Status: Active baseline
Project: `focilo`
Date: 2026-03-11

## 0) Execution Status

Current repo reality:

- desktop shell exists under `tauri-app/`
- frontend exists under `tauri-app/frontend/`
- native runtime and embedded API exist under `tauri-app/src-tauri/`
- mobile shell exists under `flutter_app/`
- mobile persistence uses SQLite through Drift on device
- local persistence is SQLite under app-local data
- current UI is a three-lane task board with KPI header, floating add-task panel, daily recap, and Pomodoro/alarm section
- current Rust API serves:
  - `GET /api/v1/dashboard`
  - `POST /api/v1/tasks`
  - `PATCH /api/v1/tasks/{id}`
  - `DELETE /api/v1/tasks/{id}`

Observed implementation gaps from audit:

- mutable localhost API is exposed with permissive CORS
- Tauri CSP is disabled
- startup failure of the embedded API is not surfaced cleanly
- add-task dialog does not implement modal behavior
- shipped workflow is promised in UI copy but not implemented in data flow
- focus-minutes KPI has no write path
- delete is single-click with no confirmation or undo
- repository docs are materially out of sync with codebase reality
- no visible test or CI baseline exists in this repo

## 1) Product Definition

`focilo` is a desktop-first personal/team productivity board built with Tauri, React, Rust, and SQLite. It should provide a reliable local task workflow with clear board state transitions, usable keyboard-first desktop interactions, and a hardened local runtime.

## 2) Scope Baseline

### In scope

- desktop app shell
- embedded local persistence
- dashboard retrieval and task mutations
- board workflow correctness
- Pomodoro and focus-session integration
- modal and destructive-action UX hardening
- security hardening for desktop runtime exposure
- documentation, testing, and verification baseline
- mobile local persistence and mobile workflow validation

### Out of scope for current baseline

- external Laravel/MySQL backend
- multi-user hosted sync service
- remote collaboration backend
- backend sync for the mobile app
- speculative feature expansion beyond task board, timer, and local desktop runtime

## 3) Build Goals

### G1. Desktop-first local reliability

- App must be usable without hidden runtime dependencies outside the packaged desktop boundary.
- Boot failures must be explicit and actionable.

### G2. Truthful workflow

- UI copy, board lanes, and backend state transitions must describe the same workflow.
- If the product says tasks move to `Shipped`, data flow must support it.

### G3. Secure local runtime

- Desktop runtime must minimize attack surface.
- No broad unauthenticated mutation surface should be exposed without a strong reason and compensating controls.

### G4. Keyboard-usable desktop UX

- Core actions must be available by keyboard.
- Modal and panel behavior must be explicit and accessible.

### G5. Durable metrics

- KPI values shown to users must have real data write paths.
- Placeholder or dead metrics are not acceptable in the active baseline.

## 4) Functional Requirements

### R1. Dashboard integrity

- `GET /api/v1/dashboard` must return task lists, tasks, and KPI values that are derived from persisted state only.
- UI must not display derived product claims that persistence cannot support.

Acceptance:

- dashboard renders from persisted local data
- every displayed KPI has a write path or is removed

### R2. Task creation

- User can create a task into an allowed list with title and optional estimate.
- Invalid list selection or invalid payload must fail as controlled validation, not generic `500`.

Acceptance:

- valid task persists and appears in board
- invalid payload returns controlled `4xx` error path

### R3. Task progress update

- Updating progress must deterministically update status.
- Completion behavior must align with board lane rules.

Acceptance:

- `0 -> todo`
- `1..99 -> in_progress`
- `100 -> done`
- if shipped-lane behavior is retained, completed tasks move according to documented rule

### R4. Task deletion safety

- Destructive deletion must require confirmation or provide immediate undo.

Acceptance:

- delete cannot occur from a single accidental click with no recovery

### R5. Focus-session persistence

- Completing a focus interval must record a focus-session event or equivalent persisted metric contribution.

Acceptance:

- `focus_minutes_today` increases through the normal UI flow

### R6. Timer behavior

- Timer state must be deterministic for start, pause, reset, and completion.
- Alarm settings must not leak resources or create unbounded browser audio contexts.

Acceptance:

- timer transitions behave consistently
- completion produces one expected alarm event

## 5) Desktop Workflow and UX Requirements

### R20. Add-task surface must be a real modal or non-modal panel by contract

- If treated as a dialog, it must include:
  - `aria-modal`
  - focus trap
  - `Esc` close
  - focus restoration
  - explicit close policy
- If treated as a non-modal panel, remove dialog semantics and define that behavior clearly.

Acceptance:

- overlay behavior matches semantics
- keyboard users can open, use, and close it safely

### R21. Keyboard-first primary actions

- Provide shortcuts or clearly supported keyboard flows for:
  - open add-task
  - close panel/dialog
  - start/pause timer
  - save progress
  - move through task controls

Acceptance:

- keyboard-only path exists for core daily actions

### R22. Desktop information hierarchy

- Keep board as the primary work surface.
- Move timer/alarm into a stable secondary region if it remains secondary utility content.
- Floating overlays must not overload the main work canvas.

Acceptance:

- primary vs secondary UI regions are explicit
- task work remains visually dominant

### R23. Empty-state guidance

- Empty task lanes and empty focus-task state must include next-action guidance, not passive text only.

Acceptance:

- every empty primary workflow state includes a CTA or explicit next step

## 6) Security and Reliability Requirements

### R30. Remove broad localhost mutation surface

- Prefer Tauri command boundaries over exposed localhost HTTP.
- If HTTP remains, lock origin and mutation surface down tightly.
- `CorsLayer::permissive()` is not allowed in the active hardened baseline.

Acceptance:

- no permissive CORS on mutable endpoints
- exposure model is documented

### R31. Restore a real CSP

- `csp: null` is not allowed without documented exception and compensating controls.

Acceptance:

- Tauri security config defines a deliberate CSP or justified narrow exception

### R32. Explicit startup-failure handling

- Failure to initialize schema, bind runtime server, or resolve required startup paths must surface a user-visible boot failure.

Acceptance:

- user sees actionable failure state instead of generic dashboard load failure

### R33. Structured validation and error envelopes

- Local API must distinguish validation failure, not found, and internal failure.

Acceptance:

- invalid list ID or malformed payload does not collapse into generic `500`

## 7) Architecture Requirements

### A1. Thin frontend API layer

- React owns render state, keyboard flow, and panel state.
- Rust owns persistence, validation, and data mutation.

### A2. Explicit data contract ownership

- Types in the frontend must match Rust payload/response shape deliberately.
- Contract drift requires coordinated update to both sides and docs.

### A3. Runtime boundary reduction

- Do not add new network surfaces when Tauri command boundaries are sufficient.

### A4. Documentation follows repo reality

- Root docs and runtime docs must describe the existing checkout only.
- Removed architectures must not remain as active instructions.

## 8) Verification Baseline

Required gates for material implementation work:

- `cd tauri-app/frontend && npm run lint`
- `cd tauri-app/frontend && npm run build`
- `cd tauri-app/src-tauri && cargo fmt --check`
- `cd tauri-app/src-tauri && cargo clippy --all-targets --all-features -- -D warnings`
- `cd tauri-app/src-tauri && cargo test`
- `cd tauri-app && npm run build` for packaging-sensitive changes

## 9) Documentation Requirements

Repository should maintain:

- `README.md`
- `AGENTS.md`
- `WORKLOG.md`
- `project.spec.yaml`
- `BUILD_SPEC.md`
- `docs/continuity.md`
- `docs/software-engineering-standards.md`

## 10) Prioritized Recommendations

1. Replace or harden the localhost HTTP mutation surface.
2. Add controlled startup failure handling.
3. Fix board workflow truthfulness for `Shipped` and focus-session persistence.
4. Convert the add-task panel into a real modal or a clearly defined non-modal panel.
5. Add delete confirmation or undo.
6. Add keyboard-first flows for daily actions.
7. Rebaseline root and Tauri docs to actual repo contents.
8. Add minimal CI and regression tests for Rust API and frontend workflow.

## 11) Current Next Step

Bring the implementation and documentation back into agreement before feature expansion:

- correct repo documentation
- define the hardened runtime boundary
- implement shipped/focus-session workflow truthfully
- add tests for the corrected behavior
