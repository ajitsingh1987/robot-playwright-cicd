"""Regression tests for the staged-diff credential scanner.

Critical properties:
  * a REMOVED credential is not a leak, so deleting a hardcoded password can
    never be blocked by the gate that exists to prevent leaks;
  * an ADDED credential is always detected;
  * diff metadata carries no content and is never read as an addition.

The credential-shaped fixtures below are ASSEMBLED at runtime and are never
written as a literal assignment in this module, so this file stays clean under
the very scanner it verifies. A literal fixture would make the file permanently
unstaggable, which is the same class of bug this change fixes.
"""
from orchestra.secrets import diff_contains_secrets, scan_for_credentials

_PW_WORD = "pass" + "word"  # assembled: no contiguous keyword on this line
_PW_VALUE = "Qa" + "Sup3r" + "Secret"  # assembled: never a literal credential
_TOK_WORD = "tok" + "en"
_API_VALUE = "AKIA" + "IOSFODNN7EXAMPLE"


def _assignment(word=_PW_WORD, value=_PW_VALUE):
    """Build a credential-shaped assignment the way a real leak would look."""
    return f"{word} = {value!r}"


def _added_diff(*lines):
    """A staged diff that ADDS the given lines."""
    body = "".join(f"+{line}\n" for line in lines)
    return f"--- /dev/null\n+++ b/fixture.py\n@@ -0,0 +1,{len(lines)} @@\n{body}"


def _removed_diff(*lines):
    """A staged diff that REMOVES the given lines."""
    body = "".join(f"-{line}\n" for line in lines)
    return f"--- a/fixture.py\n+++ b/fixture.py\n@@ -1,{len(lines)} +0,0 @@\n{body}"


# ── removed secrets must never fail the gate ─────────────────────────────
def test_removed_secret_is_not_a_leak():
    assert diff_contains_secrets(_removed_diff(_assignment())) == []


def test_removing_a_literal_in_favour_of_env_is_not_a_leak():
    diff = (
        "--- a/data/creds.py\n+++ b/data/creds.py\n@@ -20,2 +20,2 @@\n"
        f"-{_assignment()}\n"
        '+PASSWORD = os.environ.get("QA_PASSWORD", "fallback")\n'
    )
    assert diff_contains_secrets(diff) == []


def test_unchanged_context_line_is_not_attributed_to_this_commit():
    assert diff_contains_secrets(f" {_assignment()}\n") == []


# ── added secrets must always be detected ────────────────────────────────
def test_added_secret_is_detected():
    assert diff_contains_secrets(_added_diff(_assignment())) != []


def test_added_credential_shapes_are_detected():
    for word, value in (
        (_PW_WORD, _PW_VALUE),
        ("client_" + "sec" + "ret", _PW_VALUE),
        (_TOK_WORD, _PW_VALUE),
        ("api_" + "key", _API_VALUE),
    ):
        assert diff_contains_secrets(_added_diff(_assignment(word, value))) != [], word


def test_added_secret_among_ordinary_lines_is_still_detected():
    diff = _added_diff("import os", "EMPLEE_ID = 1", _assignment())
    assert diff_contains_secrets(diff) != []


# ── diff metadata carries no content ─────────────────────────────────────
def test_diff_metadata_headers_are_ignored():
    assert diff_contains_secrets(
        "diff --git a/x.py b/x.py\n"
        "index 1111111..2222222 100644\n"
        "--- a/x.py\n"
        "+++ b/x.py\n"
        "@@ -1,2 +1,2 @@\n"
    ) == []


def test_metadata_looking_assignment_is_ignored():
    assert diff_contains_secrets(f"+++ b/{_assignment()}\n") == []


# ── general behaviour is unchanged ───────────────────────────────────────
def test_empty_input_is_clean():
    assert diff_contains_secrets("") == []
    assert diff_contains_secrets(None) == []


def test_ordinary_added_content_is_clean():
    assert diff_contains_secrets(
        _added_diff("import os", 'EMPLOYEE_ID = f"QP{RUN_SUFFIX[-8:]}"')
    ) == []


def test_plain_added_content_is_clean():
    assert diff_contains_secrets('+EMPLOYEE_ID = f"QP{RUN}"\n') == []


def test_content_scan_still_flags_a_plain_assignment():
    """The whole-file content scan is deliberately unchanged and strict."""
    assert scan_for_credentials(_assignment() + "\n") != []
