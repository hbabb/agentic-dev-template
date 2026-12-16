#!/usr/bin/env bash
# Phase regressions: retry classification, exhaustion, rejected candidates, resume and origin identity.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 -I -B - "$here" <<'PY'
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

sys.path.insert(0, sys.argv[1])
import phase as fixture

WRAPPER = r"""#!/usr/bin/env python3
import os, sys, subprocess
from pathlib import Path
a = sys.argv[1:]
log = Path(os.environ["LOG"])
def record(event):
    with log.open("a") as f:
        print(event, file=f)
def once(name):
    flag = Path(os.environ["LOG"] + "." + name)
    first = not flag.exists()
    flag.touch()
    return first
code = os.getenv("GATE_EXIT")
if "acceptance" in a and code and once("gate"):
    record("verify")
    print("gate diagnostic")
    sys.exit(int(code))
if "danger-full-access" in a and os.getenv("TRAILING") and once("ws"):
    record("author")
    Path("app").write_text("work \n")
    subprocess.check_call(["git", "add", "app"])
    subprocess.check_call(["git", "commit", "--no-gpg-sign", "-qm", "feat: whitespace"])
    sys.exit(0)
if "danger-full-access" in a and os.getenv("KILLED") and once("killed"):
    record("author")
    Path("app").write_text("work\n")
    subprocess.check_call(["git", "add", "app"])
    subprocess.check_call(["git", "commit", "--no-gpg-sign", "-qm", "feat: committed work"])
    print("Killed", file=sys.stderr)  # stderr only: stdout stays empty
    sys.exit(137)
def nth(name):
    flag = Path(os.environ["LOG"] + "." + name)
    n = int(flag.read_text()) + 1 if flag.exists() else 1
    flag.write_text(str(n))
    return n
if "danger-full-access" in a and os.getenv("REVERT") and nth("rev") == 2:
    record("author")
    subprocess.check_call(["git", "rm", "-q", "app"])
    subprocess.check_call(["git", "commit", "--no-gpg-sign", "-qm", "revert: undo work"])
    sys.exit(0)
os.execv(os.environ["REAL_DOCKER"], ["docker"] + a)
"""

class Resume(fixture.Phase):
    def setUp(self):
        super().setUp()
        home = self.repo.parent
        (home / "docker-real").write_bytes((home / "docker").read_bytes())
        (home / "docker-real").chmod(0o755)
        (home / "docker").write_text(WRAPPER)
        self.env["REAL_DOCKER"] = str(home / "docker-real")
        self.pushes = home / "pushes"
        hook = home / "origin/hooks/pre-receive"
        hook.write_text(f'#!/bin/sh\necho x >> "{self.pushes}"\n')
        hook.chmod(0o755)

    def count(self, name):
        return self.log.read_text().count(name) if self.log.exists() else 0

    def state(self):
        import json

        return json.loads(next((self.repo.parent / "state").rglob("state.json")).read_text())

    def published(self, path):
        self.call("git", "fetch", "origin")
        return self.call("git", "show", "origin/feat/one:" + path)

    def raw_published(self, path):
        self.call("git", "fetch", "origin")
        return subprocess.run(
            ["git", "show", "origin/feat/one:" + path],
            cwd=self.repo, env=self.env, check=True, capture_output=True, text=True,
        ).stdout

    def assert_all_verified(self):
        self.call("git", "fetch", "origin")
        commits = self.call("git", "rev-list", "main..origin/feat/one").splitlines()
        self.assertTrue(commits)
        for commit in commits:
            self.call("git", "verify-commit", commit)

    def test_whitespace_implementation(self):
        self.env["TRAILING"] = "1"
        self.phase("", True)
        self.assertEqual(self.count("author"), 2)
        blob = self.raw_published("app")
        self.assertTrue(blob.endswith("\n"), repr(blob))
        self.assertNotRegex(blob, r"(?m)[ \t]+$")

    def test_committed_implementation_then_stderr_only_137_resumes_without_reauthoring(self):
        self.env["KILLED"] = "1"
        self.phase("", False)
        self.assertEqual(self.count("author"), 1)
        self.assertFalse(self.call("git", "ls-remote", "origin", "refs/heads/feat/one"))
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 1)
        self.assertEqual(self.state()["stage"], "waiting")
        self.assertEqual(self.published("app"), "work")
        self.assert_all_verified()

    def test_untrusted_signing_key_corrected_then_resume(self):
        home = self.repo.parent
        self.call("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(home / "untrusted"))
        self.call("git", "config", "user.signingkey", str(home / "untrusted"))
        self.phase("", False)
        self.assertFalse(self.pushes.exists())
        self.assertEqual(self.count("author"), 1)
        self.call("git", "config", "user.signingkey", "../key")
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 1)
        self.assertEqual(self.state()["stage"], "waiting")
        self.assert_all_verified()

    def test_relative_signing_key_control(self):
        self.call("git", "config", "user.signingkey", "../key")
        self.phase()
        self.assertEqual(self.count("author"), 1)
        self.assert_all_verified()

    def test_whitespace_policy_revision(self):
        self.plan.update(
            kind="policy", files=["AGENTS.md"], contents={"AGENTS.md": "Draft  \n"}
        )
        self.phase("", False)
        self.plan["contents"]["AGENTS.md"] = "Revised\n"
        self.phase()
        self.assertEqual(self.published("AGENTS.md"), "Revised")

    def test_actionable_gate_exit_11_remediates(self):
        self.env["GATE_EXIT"] = "11"
        self.phase()
        self.assertEqual(self.count("author"), 2)
        self.assertEqual(self.state()["round"], 2)

    def test_docker_125_retries_without_author_round(self):
        self.env["GATE_EXIT"] = "125"
        self.phase("", False)
        self.assertEqual(self.count("author"), 1)
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 1)
        self.assertEqual(self.state()["round"], 1)

    def test_exhausted_rounds_never_repeat_reviews(self):
        self.phase("policy-fix", False)
        before = {k: self.count(k) for k in ("author", "claude", "rabbit", "verify")}
        self.assertEqual(before["author"], 3)
        self.assertEqual(before["claude"], 3)
        self.assertEqual(before["rabbit"], 3)
        exhausted = self.state()
        self.assertEqual((exhausted["stage"], exhausted["round"]), ("exhausted", 3))
        for _ in range(2):
            self.call("just", "phase", success=False)
        after = {k: self.count(k) for k in before}
        self.assertEqual(before, after)
        self.assertEqual(self.state()["stage"], "exhausted")

    def test_rejected_message_then_reauthor(self):
        hook = self.repo / ".githooks/commit-msg"
        marker = self.repo.parent / "rejected"
        hook.write_text(
            "#!/usr/bin/env bash\n"
            f'if [ ! -e "{marker}" ]; then touch "{marker}"; echo rejected; exit 1; fi\n'
            + hook.read_text().split("\n", 1)[1]
        )
        self.phase("", False)
        self.assertEqual(self.count("author"), 1)
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 2)
        self.call("git", "fetch", "origin")
        for commit in self.call("git", "rev-list", "main..origin/feat/one").splitlines():
            self.call("git", "verify-commit", commit)

    def test_missing_key_corrected_then_resume(self):
        key = self.call("git", "config", "--global", "user.signingkey")
        self.call("git", "config", "user.signingkey", str(self.repo.parent / "missing"))
        self.phase("", False)
        self.call("git", "config", "user.signingkey", key)
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 1)
        self.call("git", "fetch", "origin")
        for commit in self.call("git", "rev-list", "main..origin/feat/one").splitlines():
            self.call("git", "verify-commit", commit)

    def test_interrupted_pr_then_main_advances(self):
        self.phase("interrupt", False)
        head = self.call("git", "ls-remote", "origin", "refs/heads/feat/one")
        self.call("git", "commit", "--allow-empty", "-qm", "docs: advance main")
        self.call("git", "push", "origin", "main")
        pushes = self.pushes.read_text()
        self.call("just", "phase")
        self.assertEqual(self.pushes.read_text(), pushes)
        self.assertEqual(self.call("git", "ls-remote", "origin", "refs/heads/feat/one"), head)
        self.assertEqual(self.count("author"), 1)
        state = self.state()
        self.assertEqual((state["stage"], state["pr"]), ("waiting", 8))

    def test_interrupted_pr_absent_after_main_advances(self):
        self.phase("interrupt", False)
        head = self.call("git", "ls-remote", "origin", "refs/heads/feat/one")
        pr = Path(str(self.log) + ".pr")
        self.assertTrue(pr.exists())
        pr.rename(pr.with_name("pr.aside"))
        self.call("git", "commit", "--allow-empty", "-qm", "docs: advance main")
        self.call("git", "push", "origin", "main")
        pushes = self.pushes.read_text()
        self.call("just", "phase")
        self.assertEqual(self.pushes.read_text(), pushes)
        self.assertEqual(self.call("git", "ls-remote", "origin", "refs/heads/feat/one"), head)
        self.assertTrue(pr.exists())
        self.assertEqual(self.count("author"), 1)
        state = self.state()
        self.assertEqual((state["stage"], state["pr"]), ("waiting", 8))

    def test_equivalent_origins_share_journal(self):
        home = self.repo.parent
        origin = str(home / "origin")
        urls = ("git@github.com:acme/repo.git", "https://github.com/acme/repo")
        for url in urls:
            self.call("git", "config", "--global", "--add", f"url.{origin}.insteadOf", url)
        real = shutil.which("git", path=self.env["PATH"])
        (home / "git").write_text(
            "#!/bin/sh\n"
            f'if [ "$1" = remote ] && [ "$2" = get-url ]; then exec "{real}" config --get remote.origin.url; fi\n'
            f'exec "{real}" "$@"\n'
        )
        (home / "git").chmod(0o755)
        self.call("git", "remote", "set-url", "origin", urls[0])
        self.assertEqual(self.call("git", "remote", "get-url", "origin"), urls[0])
        self.phase("fail", False)
        self.assertEqual(self.state()["origin"], urls[0])
        self.call("git", "remote", "set-url", "origin", urls[1])
        self.call("just", "phase")
        self.assertEqual(self.state()["origin"], urls[1])
        self.assertEqual(self.count("author"), 1)
        self.assertEqual(len(list((self.repo.parent / "state").rglob("state.json"))), 1)

    def test_host_only_relative_allowed_signers_file(self):
        # Documents behavior: a relative host-global path resolves from the host checkout.
        self.call("git", "config", "--global", "gpg.ssh.allowedSignersFile", "../allowed")
        self.assertEqual(self.call("git", "config", "--local", "--get-all", "gpg.ssh.allowedSignersFile", success=False), "")
        self.phase()
        self.call("git", "fetch", "origin")
        commits = self.call("git", "rev-list", "main..origin/feat/one").splitlines()
        self.assertTrue(commits)
        for commit in commits:
            self.call("git", "verify-commit", commit)

    def test_local_only_identity_with_use_config_only(self):
        for key in ("user.name", "user.email"):
            value = self.call("git", "config", "--global", key)
            self.call("git", "config", "--global", "--unset", key)
            self.call("git", "config", "--local", key, value)
        self.call("git", "config", "--global", "user.useConfigOnly", "true")
        self.phase()
        self.call("git", "fetch", "origin")
        self.assertEqual(
            self.call("git", "log", "-1", "--format=%an <%ae>", "origin/feat/one"),
            "Test <test@example.org>",
        )
        for commit in self.call("git", "rev-list", "main..origin/feat/one").splitlines():
            self.call("git", "verify-commit", commit)

    def test_local_only_identity_with_use_config_only_documentation(self):
        self.plan.update(kind="documentation", files=["docs/adr/new.md"])
        for key in ("user.name", "user.email"):
            value = self.call("git", "config", "--global", key)
            self.call("git", "config", "--global", "--unset", key)
            self.call("git", "config", "--local", key, value)
        self.call("git", "config", "--global", "user.useConfigOnly", "true")
        self.phase()
        self.call("git", "fetch", "origin")
        self.assertEqual(
            self.call("git", "log", "-1", "--format=%an <%ae>", "origin/feat/one"),
            "Test <test@example.org>",
        )
        for commit in self.call("git", "rev-list", "main..origin/feat/one").splitlines():
            self.call("git", "verify-commit", commit)

    def test_docs_claude_rejected(self):
        for kind in ("documentation", "implementation"):
            for file in ("docs/CLAUDE.md", "docs/adr/CLAUDE.md", "app/CLAUDE.md"):
                self.plan.update(kind=kind, files=[file])
                self.phase("", False)
        self.assertFalse(self.log.exists())

    def test_merged_head_gates_next_assignment(self):
        self.phase()
        head = self.call("git", "ls-remote", "origin", "refs/heads/feat/one").split()[0]
        self.plan.update(branch="feat/two", previous=8)
        self.env["PR_HEAD"] = "0" * 40  # merged PR carries a different head
        self.phase("", False)
        self.assertEqual(self.count("author"), 1)
        self.assertFalse(self.call("git", "ls-remote", "origin", "refs/heads/feat/two"))
        self.env["PR_HEAD"] = head  # matching merged head releases the gate
        self.phase()
        self.assertEqual(self.count("author"), 2)
        self.assertTrue(self.call("git", "ls-remote", "origin", "refs/heads/feat/two"))

    def test_repair_reverting_all_changes_then_remediation(self):
        import json

        self.env.update(GATE_EXIT="11", REVERT="1")
        for attempt in range(3):  # approved recovery may take extra resumes, never a dead end
            args = ["just", "phase"] + ([json.dumps(self.plan)] if attempt == 0 else [])
            done = subprocess.run(
                args, cwd=self.repo, env=dict(self.env, MODE=""), capture_output=True, text=True
            )
            if done.returncode == 0:
                break
            self.assertFalse(self.call("git", "ls-remote", "origin", "refs/heads/feat/one"))
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertEqual(self.count("author"), 3)
        self.assertEqual(self.state()["round"], 3)
        self.call("git", "fetch", "origin")
        self.assertEqual(self.call("git", "diff", "--name-only", "main", "origin/feat/one"), "app")

    def test_new_policy_hook_is_executable(self):
        hook = ".githooks/pre-push"
        self.plan.update(
            kind="policy",
            files=[hook, "AGENTS.md"],
            contents={hook: "#!/usr/bin/env bash\nexit 0\n", "AGENTS.md": "Policy\n"},
        )
        self.phase()
        self.call("git", "fetch", "origin")
        mode = lambda path: self.call("git", "ls-tree", "origin/feat/one", path).split()[0]
        self.assertEqual(mode(hook), "100755")
        self.assertEqual(mode("AGENTS.md"), "100644")
        self.assertEqual(mode(".githooks/commit-msg"), "100755")

    def test_show_signature_enabled(self):
        self.call("git", "config", "--global", "log.showSignature", "true")
        self.phase()
        self.call("git", "fetch", "origin")
        commits = self.call("git", "rev-list", "main..origin/feat/one").splitlines()
        self.assertTrue(commits)
        for commit in commits:
            self.call("git", "verify-commit", commit)

    def test_show_signature_enabled_on_resume(self):
        self.phase("fail", False)
        self.call("git", "config", "--global", "log.showSignature", "true")
        self.call("just", "phase")
        self.assertEqual(self.count("author"), 1)
        self.call("git", "fetch", "origin")
        for commit in self.call("git", "rev-list", "main..origin/feat/one").splitlines():
            self.call("git", "verify-commit", commit)

    def test_resume_from_newer_state_plan_after_interrupted_correction(self):
        self.plan.update(kind="policy", files=["AGENTS.md"], contents={"AGENTS.md": "Draft\n"})
        self.phase("policy-fix", False)
        self.plan["contents"]["AGENTS.md"] = "Revised\n"
        self.phase("pending", False)  # state is updated, then the run stops before active.json
        self.assertEqual(self.state()["plan"]["contents"]["AGENTS.md"], "Revised\n")
        self.call("just", "phase")  # no argument: resumes from the newer state plan
        self.assertEqual(self.published("AGENTS.md"), "Revised")
        self.assertEqual(self.state()["stage"], "waiting")

    def test_valid_documentation_control(self):
        self.plan.update(kind="documentation", files=["docs/adr/new.md"])
        self.phase()


for name in dir(fixture.Phase):
    if name.startswith("test_"):
        setattr(Resume, name, None)  # do not rerun inherited fixture tests

unittest.main(argv=["resume"])
PY
