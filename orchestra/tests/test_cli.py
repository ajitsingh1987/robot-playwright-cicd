"""Regression tests for the orchestra CLI's delivery wiring.

`python -m orchestra deliver` is the ONLY wired path that performs a real
git commit + push, so its argument plumbing is part of the delivery contract and
must be pinned:

  A. --framework-file reaches CommitPlanner as SHARED_SUPPORT (deliverable).
  B. an orchestra/ change with NO --framework-file stays UNRELATED (refused).
  C. the repeatable ownership flags reach the planner as the changeset, and an
     omitted flag never arrives as an empty list.
  D. deliver refuses when there is no run log for the given run id.
  E. delivery-plan exposes the same declaration channel.

These tests drive `orchestra.cli.main()` in-process and stub only the git-facing
boundary, so a dropped or renamed CLI flag fails here instead of silently
producing an unsafe plan during a real delivery.
"""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from orchestra import cli
from orchestra.adapters.git import GitStatusEntry
from orchestra.commit_planner import CommitPlanner
from orchestra.config import settings
from orchestra.local_gate import compute_worktree_fingerprint
from orchestra.tests.test_delivery import FakeGit

OWNED_SUITE = "tests/orangehrm_employee_creation.robot"
FRAMEWORK_SRC = "orchestra/change_intel.py"
PAGE_OBJECT = "pages/orangehrm_employee_creation_page.robot"
DATA_FILE = "data/orangehrm_employee_data.py"
RESOURCE = "resources/browser.resource"
BRANCH = "feature/qa-auto-login"
RUN_ID = "cli-delivery-0001"


def _entry(path, code="M"):
    return GitStatusEntry(index=code, worktree=" ", path=path)


def _git():
    return FakeGit(entries=[
        _entry(OWNED_SUITE),
        _entry(PAGE_OBJECT),
        _entry(DATA_FILE),
        _entry(FRAMEWORK_SRC),
    ])


def _deliverable_state(git) -> dict:
    """A run-log state whose every mandatory commit gate can pass.

    The local-gate evidence is bound to the EXACT FakeGit tree the planner will
    see (fingerprint over branch + HEAD + status entries), so `local_gate_fresh`
    is evaluated for real rather than stubbed.
    """
    return {
        "automation_mode": "AUTOMATION_FIX",
        "final_gate": {"all_satisfied": True},
        "branch": {"decision": BRANCH, "exists": True},
        "review": {"verdict": "APPROVED"},
        "regression": {"total": 42, "failed": 0, "skipped": 0, "unresolved": 0},
        "docker": {"build_exit_code": 0, "run_exit_code": 0,
                   "robot_failed": 0, "robot_skipped": 0, "output_xml_exists": True},
        "healing_attempts": 0,
        "commit_authorized": True,
        "local_gate": {
            "status": "GREEN",
            "branch": git.current_branch(),
            "head": git.head(),
            "worktree_fingerprint": compute_worktree_fingerprint(
                git, root=settings.PROJECT_ROOT
            ),
            # Robot-affecting entries are present, so a genuine GREEN must carry
            # real Robot execution evidence.
            "checks": {"pytest": True, "arch": True, "dry_run": True,
                       "branch_policy": True, "robot_ci": True},
            "reasons": [],
        },
    }


def _write_run_log(tmp_path: Path, run_id: str, state: dict) -> None:
    log = tmp_path / "results" / "orchestra" / f"{run_id}.jsonl"
    log.parent.mkdir(parents=True, exist_ok=True)
    log.write_text(
        json.dumps({"type": "transition",
                    "from": "REQUIREMENT_RECEIVED", "to": "COMMIT"}) + "\n"
        + json.dumps({"type": "evidence", "evidence": state}) + "\n",
        encoding="utf-8",
    )


@pytest.fixture
def planned(monkeypatch, tmp_path):
    """Run the CLI deliver path and capture the CommitPlan it would execute."""
    monkeypatch.chdir(tmp_path)
    git = _git()
    captured = {}
    # Captured BEFORE the patch so the recorder can delegate to the real planner.
    real_planner = CommitPlanner

    class _RecordingPlanner:
        def __init__(self, *args, **kwargs):
            pass

        def plan(self, **kwargs):
            captured.update(kwargs)
            plan = real_planner().plan(**kwargs)
            captured["plan"] = plan
            return plan

    class _NoGitDelivery:
        """Stands in for the executor: no git mutation happens in a unit test."""

        def __init__(self, git=None):
            self.git = git

        def deliver(self, plan, push=True, dry_run=False, remote="origin"):
            from orchestra.git_delivery import DeliveryAttempt

            return DeliveryAttempt(dry_run=True, reasons=["stub"])

    monkeypatch.setattr("orchestra.commit_planner.CommitPlanner", _RecordingPlanner)
    monkeypatch.setattr("orchestra.git_delivery.GitDelivery", _NoGitDelivery)
    # Kernel.deliver imports GitAdapter from the adapters module at call time, so
    # that is the seam to stub.
    monkeypatch.setattr("orchestra.adapters.git.GitAdapter", lambda *a, **k: git)
    monkeypatch.setattr(cli, "load_verdict", lambda *a, **k: None)
    _write_run_log(tmp_path, RUN_ID, _deliverable_state(git))
    return captured


# ── A: a declared framework path is deliverable ────────────────────────────
def test_deliver_forwards_framework_file_to_the_planner(planned):
    rc = cli.main([
        "deliver", "--run-id", RUN_ID, "--test-file", OWNED_SUITE,
        "--framework-file", FRAMEWORK_SRC,
    ])

    assert rc in (0, 1)
    assert planned["framework_files"] == [FRAMEWORK_SRC]
    plan = planned["plan"]
    assert plan.safe is True, plan.failed_gates
    assert FRAMEWORK_SRC in plan.files_to_stage
    assert "no_unrelated_in_commit" not in plan.failed_gates


# ── B: an undeclared framework path is still refused ───────────────────────
def test_deliver_refuses_an_undeclared_framework_change(planned):
    rc = cli.main(["deliver", "--run-id", RUN_ID, "--test-file", OWNED_SUITE])

    assert rc == 1
    plan = planned["plan"]
    assert plan.safe is False
    assert "no_unrelated_in_commit" in plan.failed_gates
    assert FRAMEWORK_SRC not in plan.files_to_stage


# ── C: repeatable ownership flags reach the planner ────────────────────────
def test_deliver_forwards_repeatable_ownership_flags(planned):
    cli.main([
        "deliver", "--run-id", RUN_ID,
        "--test-file", OWNED_SUITE,
        "--page-object", PAGE_OBJECT,
        "--resource", RESOURCE,
        "--variable", "variables/urls.py",
        "--data-file", DATA_FILE,
    ])

    assert planned["test_file"] == OWNED_SUITE
    assert planned["page_objects"] == [PAGE_OBJECT]
    assert planned["resources"] == [RESOURCE]
    assert planned["variables"] == ["variables/urls.py"]
    assert planned["data_files"] == [DATA_FILE]


def test_deliver_omits_empty_optional_plan_kwargs(planned):
    """An omitted flag must not reach the planner as an empty list.

    Empty lists would silently become an explicit "this requirement owns
    nothing" declaration, so the distinction has to survive the CLI.
    """
    cli.main(["deliver", "--run-id", RUN_ID, "--test-file", OWNED_SUITE])

    for flag in ("page_objects", "resources", "variables", "data_files",
                 "framework_files"):
        assert flag not in planned, flag


# ── D: no run log -> nothing is delivered ──────────────────────────────────
def test_deliver_refuses_without_a_run_log(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    assert cli.main(["deliver", "--run-id", "cli-delivery-does-not-exist"]) == 2


# ── E: delivery-plan exposes the same declaration channel ─────────────────
def _plan_output(tmp_path, monkeypatch, capsys, *extra) -> str:
    monkeypatch.chdir(tmp_path)
    monkeypatch.setattr(cli, "load_verdict", lambda *a, **k: None)
    monkeypatch.setattr(cli, "GitAdapter", _git)
    cli.main([
        "delivery-plan",
        "--branch", BRANCH,
        "--requirement", "employee creation",
        "--mode", "AUTOMATION_FIX",
        "--test-file", OWNED_SUITE,
        *extra,
    ])
    return capsys.readouterr().out


def test_delivery_plan_stages_a_declared_framework_file(tmp_path, monkeypatch, capsys):
    out = _plan_output(tmp_path, monkeypatch, capsys, "--framework-file", FRAMEWORK_SRC)
    assert '"no_unrelated_in_commit": true' in out
    assert FRAMEWORK_SRC in out


def test_delivery_plan_reports_an_undeclared_framework_change(tmp_path, monkeypatch, capsys):
    out = _plan_output(tmp_path, monkeypatch, capsys)
    assert '"no_unrelated_in_commit": false' in out
    assert "PLAN UNSAFE" in out
