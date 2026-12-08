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
specs/       Requirement test plans
results/     Robot Framework and Allure execution results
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

Allure CLI 2.43.0 must also be installed and available on `PATH` (for report
generation and viewing):

```powershell
npm install -g allure-commandline@2.43.0
allure --version
```

## Local run

```text
:: whole regression suite
.venv\Scripts\python -m robot --outputdir results tests

:: one requirement
.venv\Scripts\python -m robot --outputdir results tests\orangehrm_employee_lifecycle.robot
```

With Allure results (the same listener Jenkins uses):

```powershell
.venv\Scripts\python -m robot --outputdir results\run ^
    --listener allure_robotframework:results\run\allure-results ^
    tests\orangehrm_employee_lifecycle.robot
allure generate results\run\allure-results -o allure-report --clean
allure open allure-report
```

## Dynamic test data

Every scenario owns the data it writes; nothing is hardcoded and nothing is
shared with another run:

- `data/orangehrm_employee_data.py` generates the employee-creation data from a
  per-run millisecond stamp (`RUN_SUFFIX`) with a scenario-unique Employee Id
  prefix (`QA`, `QP`, `QD`, `QS`, ...).
- `data/orangehrm_employee_lifecycle_data.py` does the same for the lifecycle
  requirement with the prefix `LC` and unique first/middle/last names.

Why the Employee Id is owned: the public demo pre-fills the Employee Id field
from a **globally shared** auto-incrementing counter, so saving the pre-filled
value races every other writer of the demo ("Employee Id already exists"). The
owned id removes that shared moving part, and the unique prefix keeps the record
attributable to this run.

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
listener is enabled; `orchestra/ci_quality.py` (`python -m orchestra ci-gate`)
parses the Robot totals and the Allure statuses and requires parity, so a
reported GREEN always corresponds to a real executed run.

To view the generated reports:

```powershell
start results\run\log.html
start results\run\report.html
allure open allure-report
```

## Known Regression Status

- **Employee Lifecycle test (`tests/orangehrm_employee_lifecycle.robot`): PASS** on host and PASS in Docker (focused lifecycle evidence).
- **Full host regression:** 42 passed, 1 failed, 0 skipped, **43 total**.
- **Known unrelated failure:** `tests/orangehrm_forgot_password.robot` —
  `Reset Password Sends Link For Unknown Username`. The OrangeHRM demo now
  redirects to the reset-password failure page (`/auth/sendPasswordResetFailure`,
  "Reset password link was not sent") instead of the success message the
  existing test expects. This pre-existing test was **not modified** as part of
  the employee lifecycle assignment.
- **Full Docker regression was not executed.** Docker evidence covers only the
  focused lifecycle suite plus framework gates.
- The complete regression suite is **not GREEN**; the single failure is the
  unrelated Forgot Password demo drift documented above.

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
evidence; without it the gate is RED. The only wired real commit/push path is
`python -m orchestra deliver --run-id <id> [--execute]`
(`CommitPlanner` -> `local_gate_fresh` -> `GitDelivery`).

## CI/CD

The GitHub webhook is the only allowed trigger for the Jenkins pipeline
`Robot-Playwright-Sanity`. The job consumes the wildcards `*/feature/qa-auto-*`
AND `*/fix/qa-auto-*` (never a hard-coded branch). The pipeline builds the Docker
image, runs the orchestrator gates, executes all Robot tests, and publishes
Allure results.
<!-- Jenkins webhook validation: 2026-09-21 -->
