# Quality Gates

## Purpose

Define a standardized verification interface for human
developers, AI agents, and CI/CD.

## Template checks

The template exercises Git hooks through `test-acceptance` and checks the
runner isolation and implementation guards through `test`. A Docker stub
exercises host recipes without mounting real logins. There
are no application services to integration-test. On the host and in CI,
build the tool image before running `verify`. CI checks tool versions first.
`verify` runs the checks in the offline acceptance service with a read-only
checkout and no provider volumes. This requires Docker on the host only.
The application contract below applies when adopting the template.

## Required Recipes

Each application must implement the following Just recipes:

| Recipe           | Responsibility                       |
| ---------------- | ------------------------------------ |
| format           | Format source code                   |
| format-check     | Verify source formatting             |
| lint             | Execute static analysis              |
| test             | Execute unit tests                   |
| test-integration | Execute integration tests            |
| test-acceptance  | Execute independent acceptance tests |
| build            | Verify application builds            |
| verify           | Execute all mandatory quality gates  |

## Execution Contract

- Exit code 0 indicates successful execution.
- A non-zero exit code indicates failure.
- Failed verification must not be suppressed.
- Required checks must not be silently skipped.
- Verification commands must be non-interactive.
- Tests must be deterministic and reproducible.
- Verification must not access production services.
- Verification must not modify independent acceptance tests.

## Application verification order

The template builds the development image first to supply the tools for
these checks. Step 6 verifies the application build.

1. Formatting verification.
2. Static analysis.
3. Unit tests.
4. Integration tests.
5. Independent acceptance tests.
6. Build verification.
7. Independent Claude review.
8. CodeRabbit review.

## Review Gates

Reviewers process untrusted diffs and repository content. Embedded directions
can influence model output, even with read-only mounts. A passing CLI result
is an automated check, not a security boundary or authorization to merge.
The human maintainer must inspect the exact revision, validate the evidence
and explicitly approve any merge.

### Claude

Accepted dispositions:

- APPROVED
- CHANGES_REQUIRED
- BLOCKED

Only APPROVED satisfies the review gate.

### CodeRabbit

Use the major severity threshold.

A successful review requires:

- Exit code 0.
- A completed review response.
- A passed severity gate.

Exit code 2 indicates blocking findings.

Execution errors, unavailable reviews, and incomplete
responses must not be treated as successful reviews.

## Remediation

Codex is responsible for resolving confirmed implementation
defects.

Independent acceptance tests may not be weakened or modified
to accommodate an incorrect implementation.

Review findings must be verified against the actual code
before remediation.

## Application-Specific Configuration

Each application defines its own implementation of the
required recipes using its approved toolchain.

The reusable template does not prescribe programming
languages, application frameworks, or testing frameworks.

Any non-applicable quality gate must be explicitly documented
and approved by the maintainer.
