import time

# Runtime data for the Employee Lifecycle (create -> search -> update -> delete)
# requirement.
#
# Data generation is deliberately independent of data/orangehrm_employee_data.py:
# Robot Framework imports every `Variables` module separately, so a cross-import
# would add an implicit sys.path dependency to the suite. The two modules never
# need to share a suffix because every Employee Id carries a scenario-unique
# prefix (the creation suites own QA/QP/QD/QS/QN/QM/QL/QW; this scenario owns LC),
# so ids can never collide even when the millisecond stamps differ.
RUN_SUFFIX = str(int(time.time() * 1000))

# OrangeHRM PRE-FILLS the Employee Id field from a globally shared
# auto-incrementing counter, and that counter is shared with every other writer
# of the public demo. A scenario that saves the pre-filled value races foreign
# traffic ("Employee Id already exists"). The lifecycle scenario therefore OWNS
# its id: it types LC<8-digit stem> into the form, captures the id back from the
# saved Personal Details page, and reuses that captured value for search, update
# and delete. The last 8 digits cycle roughly every 27.8 hours and the LC prefix
# is unique to this requirement.
_ID_STEM = RUN_SUFFIX[-8:]

LIFECYCLE_EMPLOYEE_FIRST_NAME = f"QaLc{RUN_SUFFIX[-6:]}"
LIFECYCLE_EMPLOYEE_MIDDLE_NAME = "Life"
LIFECYCLE_EMPLOYEE_LAST_NAME = "Cycle"

# The update step must change a value the search reads back, so the new last
# name never equals the created one.
LIFECYCLE_EMPLOYEE_LAST_NAME_UPDATED = "CycleUpdated"

LIFECYCLE_EMPLOYEE_ID = f"LC{_ID_STEM}"

# Full name as the PIM employee-name autocomplete renders it (First Middle Last).
LIFECYCLE_EMPLOYEE_FULL_NAME = (
    f"{LIFECYCLE_EMPLOYEE_FIRST_NAME} "
    f"{LIFECYCLE_EMPLOYEE_MIDDLE_NAME} "
    f"{LIFECYCLE_EMPLOYEE_LAST_NAME}"
)
