# Robot Framework + Playwright QA Automation (CI/CD)

AI-assisted end-to-end QA automation for the OrangeHRM demo application using
Robot Framework Browser (Playwright), Allure reporting, Docker and Jenkins.

## Stack

- Python 3.12 + Robot Framework 7
- Robot Framework Browser (Playwright) -- Selenium is not used by design
- Allure (allure-robotframework)
- Docker, Jenkins, GitHub webhook-driven CI/CD
- OpenCode AI agents + MCP (`.opencode/`)

## Structure

```text
tests/       Business-level Robot Framework test scenarios (one file per requirement)
pages/       Page-specific keywords, locators and UI actions (POM)
resources/   Reusable framework keywords and browser lifecycle
variables/   Python configuration and test variables
data/        Requirement-specific test data
orchestra/   Phase 2 executable orchestration kernel (classify -> impact -> coverage -> branch -> gates)
specs/       Existing requirement test plan(s); currently only qa-e2e-login-logout.md
results/     Generated Robot Framework and Allure execution artifacts (git-ignored)
allure-report/  Generated Allure HTML report (git-ignored)
```

Roadmap: `AGENTS.md` (project hard rules), `ARCHITECTURE.md` (Phase 1 baseline).

Test ownership is one requirement per file:

```text
tests/orangehrm_login.robot                 Login
tests/orangehrm_logout.robot                Logout
tests/orangehrm_forgot_password.robot       Forgot password
tests/orangehrm_admin.robot                 Admin / user management
tests/orangehrm_employee_creation.robot     PIM employee creation
tests/orangehrm_employee_lifecycle.robot    PIM employee lifecycle (create -> search -> update -> delete)
```

## Prerequisites

- Python 3.12
- Node.js (installed once for the Playwright browsers used by
  `robotframework-browser`)
- Network access to `https://opensource-demo.orangehrmlive.com`
- Optional: Docker Desktop (container validation) and Jenkins (CI pipeline)

Credentials are environment driven and fall back to the public demo account:

```text
ORANGEHRM_USERNAME       default: Admin
ORANGEHRM_PASSWORD       default: admin123
QA_EMPLOYEE_PASSWORD     default: QaCreate@1234
```

## Installation

```text
python -m venv .venv
.venv\Scripts\pip install -r requirements.txt
.venv\Scripts\rfbrowser init
```

`rfbrowser init` downloads the Chromium build Robot Framework Browser drives.

Allure CLI 2.43.0 must also be installed and available on `PATH` for the local
report-generation and viewing commands below. Jenkins publishes Allure through
its Allure plugin rather than this CLI:

```powershell
npm install -g allure-commandline@2.43.0
allure --version
```

## Local run

Both examples below write to `results\run`, the same folder used by the
report-viewing commands. Robot overwrites `output.xml`, `log.html` and
`report.html` on each run.

```powershell
# whole regression suite
.venv\Scripts\python -m robot --outputdir results\run tests

# one requirement
.venv\Scripts\python -m robot --outputdir results\run tests\orangehrm_employee_lifecycle.robot
```

With Allure results (the same listener Jenkins uses), clear only the generated
Allure results folder first. Allure result files accumulate across runs and a
stale file set can break the CI gate's count check:

```powershell
if (Test-Path "results\run\allure-results") {
    Remove-Item "results\run\allure-results" -Recurse -Force
}
New-Item -ItemType Directory -Force "results\run\allure-results" | Out-Null

.venv\Scripts\python -m robot --outputdir results\run `
    --listener allure_robotframework:results\run\allure-results `
    tests\orangehrm_employee_lifecycle.robot
allure generate results\run\allure-results -o allure-report --clean
allure open allure-report
```

The cleanup above targets only `results\run\allure-results`. Do not delete the
entire `results\` tree as part of a normal run.

## Dynamic test data

Each scenario owns the record it writes. The values that must be unique per run
are generated at runtime from a per-run millisecond stamp (`RUN_SUFFIX`); other
fields are fixed constants:

- `data/orangehrm_employee_data.py` generates the employee-creation Employee Ids
  from the stamp with a scenario-unique prefix (`QA`, `QP`, `QD`, `QS`, ...) and
  derives the login usernames from the full stamp.
- `data/orangehrm_employee_lifecycle_data.py` generates the lifecycle Employee
  Id as `LC` + an eight-digit stamp suffix. The lifecycle first name is also
  stamp-derived (`QaLc` + six digits), while the middle name (`Life`) and the
  last names (`Cycle` / `CycleUpdated`) are fixed values.

Why the Employee Id is owned: the public demo pre-fills the Employee Id field
from a **globally shared** auto-incrementing counter, so saving the pre-filled
value races every other writer of the demo ("Employee Id already exists"). The
owned id removes that shared moving part, and the unique prefix keeps the record
attributable to this run. The eight-digit suffix cycles roughly every 27.8 hours,
so the `LC` prefix - plus the fact that the lifecycle scenario deletes its own
record - is what keeps runs attributable, not absolute uniqueness of every
name field.

## Employee lifecycle (CRUD) workflow

`tests/orangehrm_employee_lifecycle.robot` drives one continuous session:

```text
login
  -> PIM > Add Employee (first / middle / last name + runtime-owned Employee Id)
  -> save
  -> CAPTURE the persisted Employee Id from the Personal Details page
  -> PIM > Employee List: filter by the captured Employee Id
  -> assert exactly one matching row (Id + last name)
  -> open the record via the row edit action
  -> update the last name, assert the success toast
  -> reload the page and assert the new last name is served back (persistence)
  -> filter by the captured Employee Id again, assert the updated row
  -> delete via the row delete action, confirm the dialog, assert the toast
  -> filter by the captured Employee Id again, assert "No Records Found"
```

The captured Employee Id is stored in a Robot variable and reused for every
search, update and delete, so a change in the generated id can never leave a
step pointing at a stale value. Page objects live in
`pages/orangehrm_employee_lifecycle_page.robot`; the creation form itself is
reused from `pages/orangehrm_employee_creation_page.robot`.

## Reporting

Robot writes `output.xml`, `log.html` and `report.html` under the chosen
`--outputdir`. Allure results are written when the `allure_robotframework`
listener is enabled. `orchestra/ci_quality.py` (`python -m orchestra ci-gate`)
parses the Robot totals and, for a clean run, checks that the number of Allure
result files matches the Robot test total and scans the artifacts for credential
leaks. It does **not** compare each Robot test status against its Allure status.
When the Robot run is not clean (failed, skipped or unresolved tests), the gate
short-circuits to RED before the Allure count and credential checks are
evaluated.

To view the generated reports:

```powershell
start results\run\log.html
start results\run\report.html
allure open allure-report
```

## Known Regression Status

- **Employee Lifecycle test
  (`tests/orangehrm_employee_lifecycle.robot`): PASS.**
  - Local focused execution on the host: PASS.
  - Latest Jenkins full Docker regression: the lifecycle test passed
    (1 passed, 0 failed).
- **Latest Jenkins full Docker regression** (checked out
  `d7255b41135096b0afef753c603723cb0e0b4df5`, the current HEAD):
  - Robot tests: **43 total, 42 passed, 1 failed, 0 skipped**.
  - Docker image build: successful.
  - Allure report: generated and archived.
  - Robot execution artifacts: archived.
  - Framework tests: 284 passed, 17 skipped (separate pytest metric, not Robot
    tests).
  - Final quality gate: **RED**, because of the single unrelated failure below.
- **Known unrelated failure:** `tests/orangehrm_forgot_password.robot` -
  `Reset Password Sends Link For Unknown Username`. The OrangeHRM demo now
  redirects to `/web/index.php/auth/sendPasswordResetFailure` and displays
  "Reset password link was not sent" instead of the expected "Reset password
  link sent successfully". The existing assertion was **not modified or
  weakened** as part of the employee lifecycle assignment.
- **The complete regression suite is not GREEN.** The Employee Lifecycle
  assessment test itself passed; the overall quality gate is RED solely because
  of the pre-existing Forgot Password demo drift documented above.

Execution evidence provenance: the latest Jenkins run is the authoritative
full-suite Docker evidence for HEAD `d7255b4`. Locally persisted gate artifacts
under `results/` may belong to an earlier commit (for example `36ce140`) and are
**not** proof of the current HEAD; treat them as historical local runs. No
Jenkins build URL or build number is recorded in this repository, so none is
claimed here.

## Assumptions and limitations

- The target is the public OrangeHRM demo: it is slow, occasionally returns 504
  and can fail SPA bootstrap silently. The framework waits on the application's
  own signals (`Wait For Application Ready`, `Wait For No Loading Overlay`) and
  uses no fixed sleeps; a hard server stall is still a test failure.
- The lifecycle employee is created **without** login details on purpose: an
  employee that owns a system user cannot be deleted before the user is.
- The demo's Employee List is shared with other users, so assertions filter by
  the owned Employee Id and assert an exact result count rather than matching by
  name.
- The `Allure` report is a view over executed artifacts; it is never generated
  from assumptions.

## Framework / Phase 2 validation

```text
.venv\Scripts\python -m pytest orchestra/tests -q
.venv\Scripts\python -m orchestra arch
.venv\Scripts\python -m orchestra dry-run --mode NEW_AUTOMATION --scope FULL_REGRESSION
.venv\Scripts\python -m orchestra local-gate
```

`local-gate` is the executable LOCAL QUALITY GATE: it runs the checks above
(plus a branch-policy check and, when executed artifacts exist, the CI quality
gate) and exits `0` GREEN / `1` RED. GREEN is the ONLY authorizer of COMMIT/PUSH
and its verdict (`results/run/local-quality-gate.json`) is bound to the current
worktree fingerprint (status code + path + file CONTENT hash + branch + HEAD),
so a stale GREEN can never authorize new or content-modified changes. A change
that touches the Robot automation surface (`tests/`, `pages/`, `resources/`,
`variables/`, `data/`, `*.robot`, `*.resource`) requires actual Robot execution
evidence; without it the gate is RED. A persisted verdict only counts when its
fingerprint matches the current branch, HEAD and worktree content, so a verdict
bound to an older commit is not evidence for the current tree. The only wired
real commit/push path is
`python -m orchestra deliver --run-id <id> [--execute]`
(`CommitPlanner` -> `local_gate_fresh` -> `GitDelivery`). The pipeline contract
requires a GREEN verdict here; the latest observed full-suite execution verdict
is RED only because of the unrelated Forgot Password failure documented above.

## CI/CD

Jenkins job configuration (defined in the Jenkins job, not stored in this
repository) currently triggers the pipeline `Robot-Playwright-Sanity` from the
GitHub webhook, with manual "Build Now" disabled, and selects branches using the
wildcards `*/feature/qa-auto-*` and `*/fix/qa-auto-*` rather than a hard-coded
branch. Those trigger and branch-selection settings are Jenkins configuration;
the tracked `Jenkinsfile` defines the pipeline stages: build the Docker image,
run the orchestrator gates, execute all Robot tests, run the CI quality gate,
and publish/archive the Allure and Robot results.
