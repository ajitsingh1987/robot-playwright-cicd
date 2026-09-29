"""Regression tests for delivery-framework support classification.

The delivery framework package (orchestra/) is legitimate support for a
delivery, but it is proven by EXPLICIT DECLARATION rather than by the Robot-suite
import proof used for pages/resources/variables/data. These tests pin that
contract:

  A. declared framework source      -> SHARED_SUPPORT
  B. declared framework test        -> SHARED_SUPPORT
  C. pages/resources/variables/data classification is unchanged
  D. an undeclared framework change and an unrelated file stay UNRELATED
  E. no_unrelated_in_commit is still enforced end-to-end by the planner
"""
from __future__ import annotations

from orchestra.adapters.git import GitStatusEntry
from orchestra.change_intel import (
    FRAMEWORK_PREFIXES,
    SHARED_SUPPORT_PREFIXES,
    ChangeClassifier,
)
from orchestra.commit_planner import CommitPlanner
from orchestra.tests.test_delivery import FakeGit, clean_snapshot

OWNED_SUITE = "tests/orangehrm_employee_creation.robot"


def _entry(path, code="M"):
    return GitStatusEntry(index=code, worktree=" ", path=path)


# ── A / B: declared framework support ─────────────────────────────────────
def test_declared_framework_source_is_shared_support():
    report = ChangeClassifier().classify(
        [_entry("orchestra/secrets.py")],
        changeset=[OWNED_SUITE],
        requirement="employee creation",
        framework_files=["orchestra/secrets.py"],
    )
    assert report.shared_support == ["orchestra/secrets.py"]
    assert report.unrelated == []
    assert report.clean is True


def test_declared_framework_test_is_shared_support():
    report = ChangeClassifier().classify(
        [_entry("orchestra/tests/test_secrets.py", code="?")],
        changeset=[OWNED_SUITE],
        requirement="employee creation",
        framework_files=["orchestra/tests/test_secrets.py"],
    )
    assert report.shared_support == ["orchestra/tests/test_secrets.py"]
    assert report.unrelated == []
    assert report.clean is True


def test_declared_framework_uses_a_distinct_reason():
    report = ChangeClassifier().classify(
        [_entry("orchestra/secrets.py")],
        changeset=[OWNED_SUITE],
        framework_files=["orchestra/secrets.py"],
    )
    entry = report.entries[0]
    assert entry.category == "SHARED_SUPPORT"
    assert "framework" in entry.reason.lower()


# ── C: existing shared-support prefixes are unchanged ─────────────────────
def test_existing_shared_support_prefixes_preserved():
    assert set(SHARED_SUPPORT_PREFIXES) == {
        "pages/", "pages\\", "resources/", "resources\\",
        "variables/", "variables\\", "data/", "data\\",
    }


def test_framework_prefix_is_not_a_shared_support_prefix():
    """Framework must not be provable by the Robot-suite import rule."""
    for prefix in FRAMEWORK_PREFIXES:
        assert prefix not in SHARED_SUPPORT_PREFIXES


def test_automation_support_still_resolves_by_suite_import():
    """C: an imported page object is still SHARED_SUPPORT without declaration."""
    report = ChangeClassifier().classify(
        [
            _entry("tests/orangehrm_login.robot"),
            _entry("pages/orangehrm_login_page.robot"),
        ],
        changeset=["tests/orangehrm_login.robot"],
        requirement="login",
    )
    assert report.owned == ["tests/orangehrm_login.robot"]
    assert report.shared_support == ["pages/orangehrm_login_page.robot"]
    assert report.unrelated == []


def test_data_file_in_changeset_is_still_owned():
    report = ChangeClassifier().classify(
        [_entry(OWNED_SUITE), _entry("data/orangehrm_employee_data.py")],
        changeset=[OWNED_SUITE, "data/orangehrm_employee_data.py"],
        requirement="employee creation",
    )
    assert set(report.owned) == {OWNED_SUITE, "data/orangehrm_employee_data.py"}
    assert report.unrelated == []


# ── D: protection against unrelated files is intact ───────────────────────
def test_undeclared_framework_change_stays_unrelated():
    report = ChangeClassifier().classify(
        [_entry("orchestra/secrets.py")],
        changeset=[OWNED_SUITE],
        requirement="employee creation",
    )
    assert report.shared_support == []
    assert report.unrelated == ["orchestra/secrets.py"]
    assert report.clean is False


def test_framework_prefix_is_bounded_not_a_blanket_escape():
    for path in ("orchestrafoo/x.py", "src/orchestra/secrets.py", "myorchestra/x.py"):
        report = ChangeClassifier().classify(
            [_entry(path)],
            changeset=[OWNED_SUITE],
            framework_files=[path],
        )
        assert report.unrelated == [path], path


def test_unrelated_top_level_files_stay_unrelated():
    for path in ("Jenkinsfile", "requirements.txt", "README.md"):
        report = ChangeClassifier().classify(
            [_entry(path)],
            changeset=[OWNED_SUITE],
            requirement="employee creation",
        )
        assert report.unrelated == [path], path
        assert report.clean is False


def test_generated_artifacts_under_framework_are_still_excluded():
    report = ChangeClassifier().classify(
        [_entry("orchestra/__pycache__/secrets.cpython-312.pyc")],
        changeset=[OWNED_SUITE],
        framework_files=["orchestra/__pycache__/secrets.cpython-312.pyc"],
    )
    assert report.excluded == ["orchestra/__pycache__/secrets.cpython-312.pyc"]
    assert report.owned == []
    assert report.shared_support == []
    assert report.unrelated == []


def test_exploration_dumps_are_excluded_not_unrelated():
    dumps = [
        _entry("exploration/page-after-login.png"),
        _entry("exploration/dom-before-click.html"),
    ]
    report = ChangeClassifier().classify(
        dumps,
        changeset=[OWNED_SUITE],
    )
    assert report.excluded == [
        "exploration/page-after-login.png",
        "exploration/dom-before-click.html",
    ]
    assert report.owned == []
    assert report.shared_support == []
    assert report.unrelated == []


def test_exploration_dump_does_not_mask_a_real_suite_change(tmp_path):
    planner = CommitPlanner(root=tmp_path)
    git = FakeGit(entries=[
        _entry(OWNED_SUITE),
        _entry("exploration/page-after-login.png"),
    ])
    plan = planner.plan(
        requirement="employee creation",
        automation_mode="AUTOMATION_FIX",
        branch="fix/qa-auto-demo-server-stability",
        state=clean_snapshot(),
        git=git,
        test_file=OWNED_SUITE,
    )
    assert "exploration/page-after-login.png" not in plan.files_to_stage
    assert "no_unrelated_in_commit" not in plan.failed_gates


# ── E: no_unrelated_in_commit is still enforced by the planner ────────────
def test_planner_still_blocks_undeclared_framework_change(tmp_path):
    planner = CommitPlanner(root=tmp_path)
    git = FakeGit(entries=[
        _entry(OWNED_SUITE),
        _entry("orchestra/secrets.py"),
    ])
    plan = planner.plan(
        requirement="employee creation",
        automation_mode="AUTOMATION_FIX",
        branch="fix/qa-auto-demo-server-stability",
        state=clean_snapshot(),
        git=git,
        test_file=OWNED_SUITE,
    )
    assert plan.safe is False
    assert "no_unrelated_in_commit" in plan.failed_gates
    assert "orchestra/secrets.py" not in plan.files_to_stage


def test_planner_stages_declared_framework_support(tmp_path):
    planner = CommitPlanner(root=tmp_path)
    git = FakeGit(entries=[
        _entry(OWNED_SUITE),
        _entry("orchestra/secrets.py"),
        _entry("orchestra/tests/test_secrets.py", code="?"),
    ])
    plan = planner.plan(
        requirement="employee creation",
        automation_mode="AUTOMATION_FIX",
        branch="fix/qa-auto-demo-server-stability",
        state=clean_snapshot(),
        git=git,
        test_file=OWNED_SUITE,
        framework_files=["orchestra/secrets.py", "orchestra/tests/test_secrets.py"],
    )
    assert "no_unrelated_in_commit" not in plan.failed_gates
    assert set(plan.files_to_stage) == {
        OWNED_SUITE,
        "orchestra/secrets.py",
        "orchestra/tests/test_secrets.py",
    }
