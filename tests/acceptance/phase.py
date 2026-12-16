"""Drive the host recipe against a bare origin, real SSH signatures and fake providers."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

DOCKER = r"""#!/usr/bin/env python3
import os, sys, json
from pathlib import Path
from subprocess import check_call
args = sys.argv[1:]
mode = os.getenv("MODE")
log = Path(os.environ["LOG"])
def record(event):
    with log.open("a") as f:
        print(event, file=f)
if "usage" in args:
    print(json.dumps(dict(includedReviews=dict(state="available", remaining=1),
                          billingPeriod=dict(usageBillingStatus="active" if mode=="paid" else "inactive"))))
elif "review" in args:
    assert "--use-credits" not in args and "--committed" in args and "major" in args
    record("rabbit")
    if mode=="truncated": print('{"type":"start"}')
    else:
        blocked = mode=="rabbit-fix" and "fixed" not in Path("app").read_text()
        if blocked:
            print(json.dumps(dict(type="finding",severity="major",fileName="app",title="app lacks fix")))
        print(json.dumps(dict(type="complete",status="review_completed",reused=mode=="reused",
          unreviewedFileCount=int(mode=="missing"),gate=dict(threshold="major",
          status="blocked" if blocked else "passed",blockingFindings=int(blocked)))))
        sys.exit(2 if blocked or mode=="mismatch" else 0)
elif "code-reviewer" in args:
    record("claude")
    if mode=="error": sys.exit(1)
    if mode=="policy-fix": print("Revise policy\nCHANGES_REQUIRED")
    elif mode=="fix" and "fixed" not in Path("app").read_text(): print("Fix app\nCHANGES_REQUIRED")
    else: print("BLOCKED" if mode=="blocked" else "APPROVED")
elif "test-engineer" in args:
    record("tests")
    Path("tests/acceptance/new.sh").write_text("exit 0\n")
elif "exec" in args and "codex" in args:
    record("author")
    if "danger-full-access" not in args:
        print(json.dumps({"docs/adr/new.md":"decision\n"}))
    else:
        for i in range(2):
            file = "docs/architecture.md" if mode in ("escape","revert") else "app"
            Path(file).write_text(("fixed" if log.read_text().count("author")==2 else "work")+str(i)+"\n")
            check_call(["git","add",file])
            check_call(["git","commit","--no-gpg-sign","-qm","feat: step "+("ghp_"+"a"*36 if mode=="secret" else str(i))])
            if mode=="escape": break
            if mode=="revert":
                check_call(["git","rm","-q",file])
                Path("app").write_text("allowed")
                check_call(["git","add","app"])
                check_call(["git","commit","--no-gpg-sign","-qm","feat: restore"])
                break
        if mode=="lost": sys.exit(1)
elif "acceptance" in args:
    record("verify")
    if mode=="fail": sys.exit(1)
    if mode=="quality-fix" and "fixed" not in Path("app").read_text():
        print("regression in app")
        sys.exit(1)
elif "volume" in args:
    print("agentic-codex\nagentic-claude\nagentic-coderabbit")
elif args[-2:]==["id","-u"]: print(os.getuid())
"""
GH = r"""#!/usr/bin/env python3
import os,sys,json
from pathlib import Path
p=Path(os.environ["LOG"]+".pr")
a=sys.argv[1:]
assert os.environ.get("GH_REPO")!="wrong/target"
if "--head" in a and a[a.index("--head") + 1] != "feat/one":
    p = p.with_suffix("." + a[a.index("--head") + 1].replace("/", "-") + ".pr")
if a[:2]==["pr","view"]:
    head = os.getenv("PR_HEAD") or (json.loads(p.read_text())[0]["headRefOid"] if p.exists() else "a" * 40)
    state = "OPEN" if os.getenv("MODE") == "pending" else "MERGED"
    print(json.dumps(dict(state=state, baseRefName="main", headRefOid=head)))
elif a[:2]==["pr","list"]: print(p.read_text() if p.exists() else "[]")
elif a[:2]==["pr","create"]:
    assert not p.exists() and a[a.index("--base")+1]=="main"
    import subprocess
    sha=subprocess.check_output(["git","rev-parse","HEAD"],text=True).strip()
    p.write_text(json.dumps([dict(number=8,state="OPEN",isCrossRepository=False,headRefOid=sha,baseRefName="main",url="https://example.invalid/8")]))
    if os.getenv("MODE")=="interrupt": sys.exit(1)
elif a[:2]!=["auth","status"]: sys.exit(1)
"""


class Phase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        self.repo = home / "repo"
        self.log = home / "events"
        self.env = {
            "PATH": str(home) + ":" + os.environ["PATH"],
            "HOME": str(home),
            "XDG_STATE_HOME": str(home / "state"),
            "LOG": str(self.log),
            "GIT_CONFIG_NOSYSTEM": "1",
            "GH_REPO": "wrong/target",
            "MISE_TRUSTED_CONFIG_PATHS": str(home),
        }
        shim = home / "just"
        shim.write_text(
            '#!/bin/sh\n[ "$1" = validate ] && exit 0\nexec "'
            + subprocess.check_output(
                ["just", "--justfile", "-", "--evaluate", "exe"],
                input="exe := just_executable()\n",
                text=True,
            ).strip()
            + '" "$@"\n'
        )
        shim.chmod(0o755)
        for name, data in [("gh", GH), ("docker", DOCKER)]:
            file = home / name
            file.write_text(data)
            file.chmod(0o755)
        self.repo.mkdir()
        tracked = subprocess.check_output(
            ["git", "ls-files", "-z"], cwd=ROOT, text=True
        )
        for name in tracked.split("\0")[:-1]:
            source = ROOT / name
            if source.is_file() and not source.is_symlink():
                target = self.repo / name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
        self.call(
            "ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(home / "key")
        )
        (home / "allowed").write_text(
            "test@example.org " + (home / "key.pub").read_text()
        )
        for key, value in {
            "user.name": "Test",
            "user.email": "test@example.org",
            "gpg.format": "ssh",
            "user.signingkey": str(home / "key"),
            "gpg.ssh.allowedSignersFile": str(home / "allowed"),
        }.items():
            self.call("git", "config", "--global", key, value)
        self.call("git", "init", "-qb", "main")
        self.call("git", "add", ".")
        self.call("git", "commit", "-qm", "chore: seed")
        self.call("git", "clone", "--bare", ".", "../origin")
        self.call("git", "config", "--global", "commit.gpgsign", "true")
        self.call("git", "remote", "add", "origin", str(home / "origin"))
        (self.repo / "README.md").write_text("unrelated")
        self.call("git", "add", "README.md")
        self.plan = {
            "branch": "feat/one",
            "previous": 7,
            "kind": "implementation",
            "files": ["app"],
            "task": "Add feature",
        }

    def call(self, *args, mode="", success=True):
        result = subprocess.run(
            args,
            check=False,
            cwd=self.repo,
            env=dict(self.env, MODE=mode),
            text=True,
            capture_output=True,
        )
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result.stdout.strip()

    def phase(self, mode="", success=True):
        self.call("just", "phase", json.dumps(self.plan), mode=mode, success=success)
        self.assertEqual(self.call("git", "show", ":README.md"), "unrelated")
        self.assertEqual(self.call("git", "branch", "--show-current"), "main")
        if not success and mode != "interrupt":
            self.assertFalse(
                self.call(
                    "git", "ls-remote", "origin", "refs/heads/" + self.plan["branch"]
                )
            )

    def test_replay_resume(self):
        self.phase("fail", False)
        self.phase("interrupt", False)
        self.call("just", "phase")
        self.assertEqual(self.log.read_text().count("author"), 1)
        self.call("git", "fetch", "origin")
        commits = self.call("git", "rev-list", "main..origin/feat/one").splitlines()
        self.assertEqual(len(commits), 2)
        for commit in commits:
            self.call("git", "verify-commit", commit)
        self.plan.update(branch="feat/two", previous=8)
        self.phase("pending", False)

    def test_lost_agent_exit(self):
        self.phase("lost", False)
        self.call("just", "phase")
        self.assertEqual(self.log.read_text().count("author"), 1)
        self.assertEqual(self.log.read_text().count("rabbit"), 1)

    def test_gate_remediation(self):
        self.phase("quality-fix")
        self.assertEqual(self.log.read_text().count("author"), 2)
        self.assertEqual(self.log.read_text().count("rabbit"), 1)

    def test_docs(self):
        self.plan.update(kind="documentation", files=["docs/adr/new.md"])
        self.phase()

    def test_acceptance(self):
        self.plan.update(kind="acceptance", files=["tests/acceptance/new.sh"])
        self.phase()
        self.assertIn("tests", self.log.read_text())

    def test_intermediate_protected(self):
        self.phase("revert", False)
        self.assertNotIn("verify", self.log.read_text())
        state = next((self.repo.parent / "state").rglob("state.json"))
        self.assertIn(
            "Outside approved scope", (state.parent / "evidence.jsonl").read_text()
        )

    def test_signing_failure(self):
        self.call("git", "config", "user.signingkey", str(self.repo.parent / "missing"))
        self.phase(success=False)
        self.assertNotIn("verify", self.log.read_text() if self.log.exists() else "")

    def test_protected(self):
        self.phase("escape", False)
        self.assertNotIn("verify", self.log.read_text())

    def test_gates(self):
        self.phase("pending", False)
        self.assertFalse(self.log.exists())
        for mode in (
            "paid",
            "blocked",
            "truncated",
            "error",
            "reused",
            "missing",
            "mismatch",
        ):
            self.phase(mode, False)
            if mode == "paid":
                self.assertNotIn(
                    "rabbit", self.log.read_text() if self.log.exists() else ""
                )

    def test_rabbit_remediation(self):
        self.phase("rabbit-fix")
        self.assertEqual(self.log.read_text().count("rabbit"), 2)

    def test_policy(self):
        self.plan.update(
            kind="policy",
            files=["AGENTS.md"],
            contents={"AGENTS.md": "Trusted instruction\n"},
        )
        self.phase()
        self.assertNotIn("author", self.log.read_text())

    def test_policy_revision(self):
        self.plan.update(
            kind="policy", files=["AGENTS.md"], contents={"AGENTS.md": "Draft policy\n"}
        )
        self.phase("policy-fix", False)
        self.plan["contents"]["AGENTS.md"] = "Revised policy\n"
        self.phase()
        self.call("git", "fetch", "origin")
        self.assertEqual(
            self.call("git", "show", "origin/feat/one:AGENTS.md"), "Revised policy"
        )

    def test_secret_message(self):
        self.phase("secret", False)
        self.assertNotIn("verify", self.log.read_text())

    def test_new_main(self):
        self.phase("fail", False)
        self.call("git", "commit", "--allow-empty", "-qm", "docs: advance main")
        self.call("git", "push", "origin", "main")
        self.call("just", "phase")
        self.call("git", "fetch", "origin")
        self.call("git", "merge-base", "--is-ancestor", "main", "origin/feat/one")

    def test_scope(self):
        for file in [
            "docs/adr/change.md",
            "tests/acceptance/template.sh",
            "orchestration/phase.py",
            "../app",
            ".git/config",
            "justfile",
        ]:
            self.plan.update(files=[file])
            self.phase(success=False)
        self.assertFalse(self.log.exists())

    def test_remediation(self):
        self.phase("fix")
        self.assertGreaterEqual(self.log.read_text().count("verify"), 2)
        self.assertEqual(self.log.read_text().count("claude"), 2)


if __name__ == "__main__":
    unittest.main()
