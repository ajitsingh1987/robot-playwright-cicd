import os
import time

RUN_SUFFIX = str(int(time.time() * 1000))

# Every Employee Id used by the Add Employee scenarios is generated from the
# run's millisecond stamp with a scenario-unique prefix.
#
# OrangeHRM PRE-FILLS the Employee Id field on load from a globally shared
# auto-incrementing counter (observed 0697 -> 0698 -> 0699). That counter is
# shared with every other writer of the public demo, so a scenario that saves
# without owning its id races foreign traffic: a pre-filled 0698 was already
# consumed by another automation run, the save came back with
# "Employee Id already exists", the page never navigated, and the success
# assertion burned its full timeout. Owning the id removes that shared mutable
# input, so the save is decided only by the fields the scenario actually sets.
# The last 8 digits of the millisecond stamp cycle roughly every 27.8 hours and
# every id carries a distinct prefix, so ids cannot collide within a run or
# between consecutive runs.
_ID_STEM = RUN_SUFFIX[-8:]

EMPLOYEE_FIRST_NAME = "QaAutomation"
EMPLOYEE_MIDDLE_NAME = "Run"
EMPLOYEE_LAST_NAME = "Creator"

EMPLOYEE_FIRST_NAME_WITH_CREDENTIALS = f"QaLogin{RUN_SUFFIX[-6:]}"
EMPLOYEE_LAST_NAME_WITH_CREDENTIALS = "L"

EMPLOYEE_FIRST_NAME_NO_LOGIN = f"QaPlain{RUN_SUFFIX[-6:]}"
EMPLOYEE_LAST_NAME_NO_LOGIN = "P"
EMPLOYEE_ID_NO_LOGIN = f"QP{_ID_STEM}"

EMPLOYEE_FIRST_NAME_DUPLICATE = f"QaDupe{RUN_SUFFIX[-6:]}"
EMPLOYEE_LAST_NAME_DUPLICATE = "D"

VALID_EMPLOYEE_ID = f"QA{_ID_STEM}"

# The "Employee Creation Rejects Existing Username" scenario saves twice: the
# first save must be ACCEPTED and the second must be rejected only because the
# username is taken. Both ids are owned so the second rejection can never be
# attributed to a colliding Employee Id instead.
EMPLOYEE_ID_DUPLICATE_PRIMARY = f"QD{_ID_STEM}"
EMPLOYEE_ID_DUPLICATE_SECONDARY = f"QS{_ID_STEM}"

# Rejection-path ids. These scenarios never create a record, but owning an id
# keeps the rejection attributable to the field under test: without one the
# shared pre-fill can add an unrelated "Employee Id already exists" message that
# competes with the message the scenario asserts.
EMPLOYEE_ID_REQUIRED_NAMES = f"QN{_ID_STEM}"
EMPLOYEE_ID_PASSWORD_MISMATCH = f"QM{_ID_STEM}"
EMPLOYEE_ID_LOGIN_DETAILS = f"QL{_ID_STEM}"
EMPLOYEE_ID_WEAK_PASSWORD = f"QW{_ID_STEM}"

EMPLOYEE_USERNAME = f"qacreate_{RUN_SUFFIX}"
DUPLICATE_USERNAME = f"qadupe_{RUN_SUFFIX}"
WEAK_PASSWORD_USERNAME = f"qaweak_{RUN_SUFFIX}"
MISMATCH_USERNAME = f"qamismatch_{RUN_SUFFIX}"
EMPLOYEE_PASSWORD = os.environ.get("QA_EMPLOYEE_PASSWORD", "QaCreate@1234")
EMPLOYEE_PASSWORD_DIFFERENT = os.environ.get("QA_EMPLOYEE_PASSWORD_DIFFERENT", "QaCreate@9999")
EMPLOYEE_PASSWORD_WEAK = os.environ.get("QA_EMPLOYEE_PASSWORD_WEAK", "weakpass")
EMPLOYEE_PASSWORD_WEAK_HINT = "Your password must contain minimum 1 number"
EMPLOYEE_EMP_NUMBER_PREFIX = "/pim/viewPersonalDetails/empNumber/"
