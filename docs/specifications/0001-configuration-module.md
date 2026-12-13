# Configuration Module

## Status

Approved

## Objective

Implement centralized configuration loading and validation
for the agentic development orchestration engine.

## Implementation

Module: `scripts/config.py`

Use Python's standard library. Do not introduce external
runtime dependencies.

## Functional Requirements

- FR-001: Load configuration from agents.toml.
- FR-002: Accept an explicit configuration file path.
- FR-003: Validate required sections and configuration keys.
- FR-004: Validate configuration value types.
- FR-005: Validate numeric limits and execution timeouts.
- FR-006: Resolve configured paths relative to the project root.
- FR-007: Reject workspace paths outside the project root.
- FR-008: Reject unsupported CodeRabbit severity thresholds.
- FR-009: Reject configurations enabling automatic pushes.
- FR-010: Reject configurations enabling automatic merges.
- FR-011: Reject configurations enabling paid review credits.
- FR-012: Provide actionable configuration error messages.
- FR-013: Return a typed configuration object.
- FR-014: Perform no agent execution or container operations
  during configuration loading.

## Technical Requirements

- Use tomllib for TOML parsing.
- Use dataclasses for typed configuration objects.
- Use pathlib for filesystem paths.
- Provide a dedicated ConfigurationError exception.
- Provide complete type annotations.
- Document public interfaces.
- Follow AGENTS.md.

## Acceptance Criteria

- Valid configurations load successfully.
- Missing configuration files produce actionable errors.
- Invalid TOML produces actionable errors.
- Missing required configuration values are rejected.
- Incorrect value types are rejected.
- Invalid numeric limits are rejected.
- Unsafe filesystem paths are rejected.
- Unauthorized push, merge, and paid-credit settings are rejected.
- Configuration loading produces no external side effects.

## Testing

Claude owns independent acceptance tests.

Codex owns implementation and implementation-specific unit tests.

Independent acceptance tests must be established before
implementation begins.

Use Python's standard unittest library.

## Out of Scope

- Agent execution.
- Docker lifecycle management.
- Git workspace management.
- Logging.
- Review processing.
- Workflow coordination.
