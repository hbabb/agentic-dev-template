# Operating an authorized phase

The owner supplies the assignment and merges each completed PR. The host
coordinator translates the assignment into a JSON argument, runs the recipe
and reports the PR and evidence. For example, given approval to document
an existing retention decision after PR 42, the host runs

```sh
just phase '{"branch":"docs/retention","previous":42,"kind":"documentation","files":["docs/adr/retention.md"],"task":"Document the approved retention decision and its tests."}'
```

Use a unique conventional branch, the prior PR number, exact repository
paths and acceptance criteria. Use zero only for the first assignment
without a predecessor. The journal binds later assignments to the previous
PR. For journaled PRs, the merged head must match the signed, reviewed head.
A closed unmerged PR never releases the gate.

## Trust and setup

Use a trusted checkout of the approved template with its hooks installed,
a credential-free GitHub origin, authenticated GitHub CLI, working host
signing and signature verification, Python 3.10+ and the Docker setup in
[README](../README.md). Keep CodeRabbit automatic credit continuation off.
Both inactive usage billing and available included reviews are required.
Keep the checkout, assignment, tracked files and diagnostic output secret-free.
The task receives committed content from remote main. Local edits remain in
the operator checkout. Template updates require rebuilding the image.

| Kind | Author and boundary |
| --- | --- |
| documentation | A read-only Codex documentation session proposes full text for named Markdown or DBML files under docs, or README.md. The host writes the proposal. Include only previously approved decisions. |
| policy | The trusted coordinator supplies a `contents` object mapping exact policy paths to host-authored text. Files directly under .githooks are executable. Never take executable policy from an implementation agent. |
| acceptance | Claude test-engineer writes named Bash suites directly under tests/acceptance. |
| implementation | Codex integrates work in an isolated clone. Only approved application and unit-test paths may change. |

A phase must pass the current gates independently. Keep new contract tests
compatible with their merge baseline. Never weaken a test to publish a phase.
Application integrations must map their additional build, service and test
gates into the isolated verification step before enabling publication.

## Evidence and interruption

The host reruns `just phase` to resume. A per-repository lock serializes work
under `$XDG_STATE_HOME/agentic-dev/phases` (default `~/.local/state` for
XDG state). The recipe reports the directory. It contains the assignment,
private clones, atomic state snapshots and review and gate evidence keyed
by commit. SSH and HTTPS GitHub URLs share the journal. Conflicting
journals require owner intervention. Restrict access as for source code.
The signer is never mounted. Correct signing settings in the trusted
checkout before retrying a failed signature.

The coordinator validates each parent, path, mode and commit message before
replaying a series. It checks the tree and signature at every replay step.
If implementation exits after committing, the host retains the candidate
for validation on resume. Other interrupted roles without a recorded
handoff start in a fresh clone. A signing attempt that fails verification
is retained privately and the unverified step must be signed again.
A recorded handoff resumes validation. Remove generated artifacts, including
ignored files, before handoff. A rejected handoff is retained for diagnosis
and the next run starts from the trusted tip. A failed gate or incomplete review
leaves the revision unpublished for retry. The author gets actionable gate
failures and review blockers for up to three rounds. For policy findings,
the host resubmits the same assignment with corrected `contents` only.
Each changed revision repeats gates
and both independent reviews. After three failed rounds the journal stops
further attempts, including reviews. Escalate to the owner with the saved
evidence. Escalate scope conflicts immediately.

Publication rechecks signatures and the remote base and head. A retry
reconciles an existing matching branch and PR without force-pushing or
creating duplicates. If main advances after a successful push, the host
can still open the missing PR for the exact reviewed remote head without
pushing again. If main advances before push, the next run archives
the unpublished attempt and starts afresh from main. A divergent published
branch blocks publication. The host stops at
the PR and checks GitHub for a merge into main before starting the next
authorized assignment. It never merges, deploys or changes branch rules.
