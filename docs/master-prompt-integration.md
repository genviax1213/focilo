# Master Prompt Integration

Purpose: Record how `focilo` maps to the shared orchestrator prompt chain at [master_prompt.md](/mnt/rll/projects/ai-docs-and-study/master_prompt.md).

## Source Chain

Load order:

1. [project.spec.yaml](/mnt/rll/projects/focilo/project.spec.yaml)
2. [master_prompt.md](/mnt/rll/projects/ai-docs-and-study/master_prompt.md)
3. Prompt chain referenced by the master prompt:
   - [production_ai_agent_operating_manual.md](/mnt/rll/projects/ai-docs-and-study/prompts/governance/production_ai_agent_operating_manual.md)
   - [codex_cli_master_rules.md](/mnt/rll/projects/ai-docs-and-study/prompts/governance/codex_cli_master_rules.md)
   - [system_architecture_baseline.md](/mnt/rll/projects/ai-docs-and-study/prompts/architecture/system_architecture_baseline.md)
   - one relevant stack prompt
   - [repository_aware_pattern.md](/mnt/rll/projects/ai-docs-and-study/prompts/repository/repository_aware_pattern.md)
   - [interactive_iteration.md](/mnt/rll/projects/ai-docs-and-study/prompts/iteration/interactive_iteration.md)
   - [verification_driven_pattern.md](/mnt/rll/projects/ai-docs-and-study/prompts/verification/verification_driven_pattern.md)
   - [mid_execution_steering.md](/mnt/rll/projects/ai-docs-and-study/prompts/steering/mid_execution_steering.md) when redirecting

## Chosen Stack Mapping

Primary:

- [rust_tauri_sqlite.md](/mnt/rll/projects/ai-docs-and-study/prompts/stack_specific/rust_tauri_sqlite.md)

Secondary when desktop runtime architecture is the dominant concern:

- [rust_tauri_architecture.md](/mnt/rll/projects/ai-docs-and-study/prompts/stack_specific/rust_tauri_architecture.md)

Not active for current repo reality:

- [react_laravel_mysql_sqlite.md](/mnt/rll/projects/ai-docs-and-study/prompts/stack_specific/react_laravel_mysql_sqlite.md)

Reason:

- the active checkout is a Tauri desktop app with a React frontend, Rust runtime, and SQLite persistence
- there is no Laravel backend or MySQL service in the current repository state

## Optional Discovery Layer

Use only when requirements are unclear or when rebuilding from an external reference product:

- [app_workflow_analysis.md](/mnt/rll/projects/ai-docs-and-study/prompts/research/app_workflow_analysis.md)
- [platform_deconstruction.md](/mnt/rll/projects/ai-docs-and-study/prompts/research/platform_deconstruction.md)

## Repository Interpretation

- [project.spec.yaml](/mnt/rll/projects/focilo/project.spec.yaml) is the authoritative project-specific execution contract
- [AGENTS.md](/mnt/rll/projects/focilo/AGENTS.md) provides repository-operating rules
- [BUILD_SPEC.md](/mnt/rll/projects/focilo/BUILD_SPEC.md) captures product and implementation requirements
- [software-engineering-standards.md](/mnt/rll/projects/focilo/docs/software-engineering-standards.md) adapts the shared standards baseline into local repository policy
- [continuity.md](/mnt/rll/projects/focilo/docs/continuity.md) captures restart-safe project state and next-action context
- [WORKLOG.md](/mnt/rll/projects/focilo/WORKLOG.md) records persistent task checkpoints and execution continuity

## Focilo-Specific Interpretation Rules

- Repository reality overrides stale documentation until docs are corrected.
- The active product is local-first and desktop-first.
- Security-sensitive runtime work must prefer reducing the localhost HTTP surface rather than expanding it.
- UI copy, KPI labels, and task-state behavior must remain aligned.
- Desktop interaction expectations apply:
  - keyboard-first coverage for primary actions
  - true modal behavior for dialog surfaces
  - confirmation or undo for destructive actions

## Practical Rule

When guidance conflicts:

1. follow [project.spec.yaml](/mnt/rll/projects/focilo/project.spec.yaml)
2. then [AGENTS.md](/mnt/rll/projects/focilo/AGENTS.md)
3. then current repository reality
4. then [BUILD_SPEC.md](/mnt/rll/projects/focilo/BUILD_SPEC.md)
5. then the shared master prompt chain

## Current Recommended Next Step

Use the prompt chain to drive the first remediation slice defined in [BUILD_SPEC.md](/mnt/rll/projects/focilo/BUILD_SPEC.md):

1. correct runtime and README truthfulness
2. constrain or replace the mutable localhost API surface
3. restore explicit CSP
4. make startup failure explicit to the user
