# Engineering Instructions

## Authority

- Approved specifications and architecture decision records (ADRs)
  govern implementation.
- The human maintainer retains architectural and product authority.
- Do not introduce unapproved architectural changes.
- Do not silently change requirements or acceptance criteria.
- Follow existing project conventions.

## Agent Responsibilities

### Codex

- Coordinate feature implementation.
- Delegate independent tasks to specialized subagents.
- Implement approved requirements.
- Write implementation-specific unit tests.
- Integrate and verify delegated changes.
- Resolve confirmed review findings.

### Claude

- Develop independent acceptance and contract tests.
- Review implementations against approved requirements.
- Identify architectural, security, and quality defects.
- Remain independent of production implementation.

### CodeRabbit

- Perform additional automated code reviews.
- Identify defects and potential improvements.
- Provide findings for evaluation and remediation.

## Engineering Workflow

1. Read relevant specifications and ADRs.
2. Identify requirements, dependencies, and acceptance criteria.
3. Establish independent acceptance tests.
4. Decompose implementation into manageable tasks.
5. Delegate independent tasks where appropriate.
6. Implement approved requirements.
7. Execute deterministic quality gates.
8. Perform independent code reviews.
9. Resolve confirmed defects.
10. Produce a completion report.

## Delegation

- Delegate substantial independent tasks to specialized subagents.
- Assign explicit responsibilities and file ownership.
- Use isolated Git worktrees for concurrent independent changes.
- Avoid unnecessary delegation of trivial tasks.
- The coordinating agent is responsible for integration and
  final verification.

## Software Engineering Principles

- Prefer simple, maintainable solutions.
- Follow DRY, SOLID, KISS, and YAGNI where applicable.
- Avoid unnecessary abstractions and dependencies.
- Maintain clear separation of concerns.
- Follow idiomatic language and framework conventions.
- Address root causes rather than symptoms.
- Do not introduce unrelated changes.

## Testing

- Follow test-driven development where practical.
- Derive independent acceptance tests from approved requirements.
- Establish acceptance tests before implementation when feasible.
- Protect independent acceptance tests from implementation changes.
- Cover boundary conditions, failure scenarios, and regressions.
- Keep tests deterministic and reproducible.
- Never disable, skip, or weaken tests to obtain passing results.
- Never misrepresent test results or coverage.

## Dependency Management

- Use mise to manage runtimes and package-manager versions.
- Use native package managers to manage application dependencies.
- Invoke supported package managers through Socket Firewall (sfw)
  when acquiring dependencies.
- Do not rely on interactive shell aliases in automation.
- Do not bypass blocked dependency installations.
- Preserve dependency lockfiles.
- Avoid unnecessary dependency upgrades.

## Version Control

### Branches

Use trunk-based development with short-lived branches.

Branch naming format:

    type/kebab-case-description

Allowed types:

- feat
- fix
- docs
- style
- refactor
- perf
- test
- build
- ci
- chore
- revert

### Commits

Follow Conventional Commits 1.0.0.

Commit format:

    type(scope): description

- Use imperative language.
- Keep commits atomic and logically cohesive.
- Include additional context in commit bodies when necessary.
- Explicitly identify breaking changes.
- Never commit secrets.
- Never bypass Git hooks.

### Permissions

Agents may create local branches, worktrees, and commits
within their assigned tasks.

Agents must not:

- Commit directly to main.
- Force-push branches.
- Rewrite shared history.
- Push without explicit authorization.
- Merge without human approval.

## Execution and Autonomy

Execute routine engineering operations without requesting
human approval, within the assigned environment and permissions.

Routine operations include:

- Reading and editing assigned files.
- Installing approved development dependencies.
- Building applications.
- Formatting and linting.
- Executing tests.
- Debugging.
- Creating local commits.
- Resolving confirmed defects.

Escalate only material blockers, including:

- Unresolved or conflicting requirements.
- Unapproved architectural decisions.
- Security restrictions.
- Missing required credentials or resources.
- Exhausted automated remediation attempts.

Do not bypass security controls to resolve a blocker.

## Security

- Operate within the assigned execution environment.
- Never access production systems or credentials.
- Never expose secrets in code, logs, or reports.
- Never access unrelated repositories or personal files.
- Never modify host infrastructure.
- Never perform unauthorized deployments.
- Follow least-privilege principles.

## Documentation

- Keep documentation synchronized with implementation.
- Record architectural decisions in ADRs.
- Document public interfaces and operational requirements.
- Explain non-obvious engineering decisions.
- Do not modify approved requirements without authorization.

## Definition of Done

A task is complete when:

- All applicable acceptance criteria are satisfied.
- Required tests pass.
- Formatting and linting checks pass.
- Build verification succeeds.
- Independent reviews are completed.
- Confirmed critical and high-severity defects are resolved.
- Relevant documentation is updated.
- Changes are committed using Conventional Commits.

## Completion Report

Report:

- Implementation summary.
- Acceptance criteria status.
- Verification results.
- Review findings and resolutions.
- Remaining defects or blockers.
- Changed files.
- Local commits.

Clearly distinguish verified results from assumptions and
unverified claims.
