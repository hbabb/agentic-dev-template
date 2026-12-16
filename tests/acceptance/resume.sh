#!/usr/bin/env bash
# Phase regressions: retry classification, exhaustion, rejected candidates, resume and origin identity.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 -I -B - "$here" <<'PY'
import shutil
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

    def test_whitespace_implementation(self):
        self.env["TRAILING"] = "1"
        self.phase("", True)
        self.assertEqual(self.count("author"), 2)
        self.assertNotRegex(self.published("app"), r"(?m)[ \t]+$")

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

    def test_valid_documentation_control(self):
        self.plan.update(kind="documentation", files=["docs/adr/new.md"])
        self.phase()


for name in dir(fixture.Phase):
    if name.startswith("test_"):
        setattr(Resume, name, None)  # do not rerun inherited fixture tests

unittest.main(argv=["resume"])
PY
