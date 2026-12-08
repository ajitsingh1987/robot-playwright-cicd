*** Settings ***
Library    Browser
Variables    ../variables/credentials.py
Variables    ../variables/urls.py
Variables    ../data/orangehrm_employee_lifecycle_data.py
Resource    ../resources/browser.resource
Resource    ../pages/orangehrm_login_page.robot
Resource    ../pages/orangehrm_employee_creation_page.robot
Resource    ../pages/orangehrm_employee_lifecycle_page.robot
Suite Setup    Start Browser
Test Setup    Start Isolated Context
Test Teardown    Stop Isolated Context
Suite Teardown    Stop Browser

*** Test Cases ***
Employee Lifecycle Can Be Created Searched Updated And Deleted
    [Documentation]    Verify the full PIM employee lifecycle in one session:
    ...    an admin logs in, creates an employee with a runtime-owned Employee
    ...    Id, captures the persisted Id from the saved Personal Details page,
    ...    finds the employee by that Id, updates the last name, re-finds the
    ...    employee by Id with the updated value, deletes it from the Employee
    ...    List, and finally proves a search for the deleted Id returns no
    ...    records.
    ...
    ...    The Employee Id is never hardcoded: data/
    ...    orangehrm_employee_lifecycle_data.py generates LC<8-digit run stem>
    ...    so the record is attributable and cannot collide with the creation
    ...    suites (QA/QP/QD/...) or with the shared demo auto-increment, and the
    ...    Id used for every later step is the one READ BACK from the
    ...    application after the save.
    ...
    ...    The employee is created WITHOUT login details on purpose: an
    ...    employee that owns a system user cannot be deleted before the user
    ...    is, so owning no login keeps the delete step a real deletion of the
    ...    record under test.
    Login With Credentials    ${ORANGEHRM_USERNAME}    ${ORANGEHRM_PASSWORD}
    Verify Dashboard Page Contains    Dashboard

    Go To Add Employee Page
    Enter Employee First Name    ${LIFECYCLE_EMPLOYEE_FIRST_NAME}
    Enter Employee Middle Name    ${LIFECYCLE_EMPLOYEE_MIDDLE_NAME}
    Enter Employee Last Name    ${LIFECYCLE_EMPLOYEE_LAST_NAME}
    Enter Employee Id    ${LIFECYCLE_EMPLOYEE_ID}
    Click Add Employee Save
    Verify Employee Saved Successfully

    ${captured_employee_id}=    Capture Employee Id From Personal Details
    Should Not Be Empty    ${captured_employee_id}
    ...    msg=The saved Personal Details page did not expose the persisted Employee Id.
    Should Be Equal As Strings
    ...    ${captured_employee_id}
    ...    ${LIFECYCLE_EMPLOYEE_ID}
    ...    msg=The Employee Id persisted by the application differs from the runtime-owned Id.
    Set Suite Variable    ${CAPTURED_EMPLOYEE_ID}    ${captured_employee_id}

    Search Employee By Id    ${CAPTURED_EMPLOYEE_ID}
    Verify Employee Row Matches Id
    ...    ${CAPTURED_EMPLOYEE_ID}
    ...    ${LIFECYCLE_EMPLOYEE_LAST_NAME}

    Open Employee Details From Employee List    ${CAPTURED_EMPLOYEE_ID}
    Update Employee Last Name In Personal Details    ${LIFECYCLE_EMPLOYEE_LAST_NAME_UPDATED}
    Verify Personal Details Last Name    ${LIFECYCLE_EMPLOYEE_LAST_NAME_UPDATED}

    # Re-read the value after a full page load so the assertion proves the
    # update reached the server and is not just the value left in the input.
    Reload Personal Details
    Verify Personal Details Last Name    ${LIFECYCLE_EMPLOYEE_LAST_NAME_UPDATED}

    Search Employee By Id    ${CAPTURED_EMPLOYEE_ID}
    Verify Employee Row Matches Id
    ...    ${CAPTURED_EMPLOYEE_ID}
    ...    ${LIFECYCLE_EMPLOYEE_LAST_NAME_UPDATED}

    Delete Employee By Id    ${CAPTURED_EMPLOYEE_ID}
    Verify Employee Deleted Successfully

    Search Employee By Id    ${CAPTURED_EMPLOYEE_ID}
    Verify No Employee Records Found    ${CAPTURED_EMPLOYEE_ID}
