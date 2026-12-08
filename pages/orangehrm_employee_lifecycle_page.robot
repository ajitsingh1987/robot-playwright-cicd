*** Settings ***
Library    Browser
Variables    ../variables/urls.py
Resource    ../resources/browser.resource

*** Variables ***
${EMPLOYEE_LIST_PATH}           /web/index.php/pim/viewEmployeeList
${EMPLOYEE_LIST_URL}            ${ORANGEHRM_BASE_URL}${EMPLOYEE_LIST_PATH}

${EMPLOYEE_LIST_HEADING}        //h5[contains(@class,"oxd-table-filter-title")][normalize-space()="Employee Information"]
${PERSONAL_DETAILS_HEADING}     //h6[contains(@class,"orangehrm-main-title")][normalize-space()="Personal Details"]

# The Employee Id field renders with the same input-group markup on the Add
# Employee form, the Personal Details page and the Employee List filter, and the
# input itself carries no name, id or placeholder. The label is therefore the
# only unambiguous anchor; a positional selector silently binds to the Employee
# Name autocomplete or the Employment Status dropdown instead.
${EMPLOYEE_ID_INPUT}            //div[contains(@class,"oxd-input-group")][.//label[normalize-space()="Employee Id"]]//input

# Personal Details renders three cards (Personal Details, Custom Fields,
# Attachments) and TWO Save buttons, so the button is scoped to the form that
# owns the last name field rather than taking the first Save on the page.
${PERSONAL_DETAILS_FORM}        //form[.//input[@name="lastName"]]
${PERSONAL_DETAILS_LAST_NAME_INPUT}    ${PERSONAL_DETAILS_FORM}//input[@name="lastName"]
${PERSONAL_DETAILS_SAVE_BUTTON}    ${PERSONAL_DETAILS_FORM}//button[@type="submit"]

${EMPLOYEE_SEARCH_BUTTON}       //button[@type="submit"][normalize-space()="Search"]

# Data rows only: the count is scoped to the table BODY (role=rowgroup) so the
# header row and the hidden duplicate nodes inside a row wrapper are excluded.
# `oxd-table-card` is NOT used as the row locator because that class is rendered
# twice per record (row wrapper + checkbox cell), which would double every count.
${EMPLOYEE_TABLE_BODY}          //div[contains(@class,"oxd-table-body")]
${EMPLOYEE_TABLE_ROW}           ${EMPLOYEE_TABLE_BODY}//div[@role="row"]
${NO_RECORDS_TEXT}              //span[normalize-space()="No Records Found"]

# The Personal Details page renders its form shell before the employee record is
# loaded: every field exists and is visible with an EMPTY value for a few
# seconds, then the asynchronous GET populates it. Waiting for "the input is
# visible" therefore reads an empty value and, worse, lets an update step type
# into a form the load is about to overwrite. The populated-value budget is
# separate from the element budget because it bounds a second, slower render.
${PERSONAL_DETAILS_LOAD_TIMEOUT}    60s

${UPDATE_SUCCESS_TOAST}         //p[contains(@class,"oxd-text--toast-message")][normalize-space()="Successfully Updated"]
${DELETE_SUCCESS_TOAST}         //p[contains(@class,"oxd-text--toast-message")][normalize-space()="Successfully Deleted"]

# The dialog title is "Are you Sure?" (capital S) -- matched exactly so this
# cannot pass on an unrelated dialog or on the reopen-confirmation prompt.
${DELETE_DIALOG_TEXT}           //p[normalize-space()="Are you Sure?"]
${DELETE_CONFIRM_YES}           //button[normalize-space()="Yes, Delete"]

*** Keywords ***
Go To Employee List Page
    [Documentation]    Navigates the ACTIVE page to the PIM Employee List and
    ...    waits for the list to be usable.
    ...
    ...    In-app navigation (Go To) is used instead of opening a new tab so the
    ...    suite never accumulates pages inside the isolated context; the
    ...    lifecycle steps are one continuous session, so every step must act on
    ...    the page the previous step left behind. `commit` is used so the
    ...    navigation is not gated on a bootstrap the SPA may never finish.
    Go To    ${EMPLOYEE_LIST_URL}    wait_until=commit
    Wait Until Employee List Page Ready

Wait Until Employee List Page Ready
    # The list is client rendered: the route resolves while the body is still
    # empty for a few seconds, so the heading is the only signal that
    # distinguishes "still rendering" from "failed to render". Wait For
    # Application Ready recovers the observed silent bootstrap stall by
    # reloading the page, bounded by its own attempt budget.
    Wait For Application Ready    ${EMPLOYEE_LIST_HEADING}
    Wait For No Loading Overlay    timeout=60s

Search Employee By Id
    [Documentation]    Opens the Employee List fresh, filters by Employee Id and
    ...    submits the search.
    ...
    ...    The filter is applied by the Search submit, not by typing, and the
    ...    page is re-opened on every search so the results can only be produced
    ...    by THIS id instead of a filter left over from a previous step.
    [Arguments]    ${employee_id}

    Go To Employee List Page

    Wait For Elements State
    ...    ${EMPLOYEE_ID_INPUT}
    ...    visible
    ...    timeout=30s

    Fill Text    ${EMPLOYEE_ID_INPUT}    ${employee_id}

    # The Search control reports itself visible while the list is still under
    # its loading overlay, and a click issued in that window is swallowed, so
    # the overlay is cleared before the submit.
    Wait For No Loading Overlay    timeout=60s
    Click    ${EMPLOYEE_SEARCH_BUTTON}
    Wait For No Loading Overlay    timeout=60s

Employee Row Locator
    [Documentation]    Builds the locator for the Employee List row whose Id cell is
    ...    exactly ${employee_id}.
    ...
    ...    The pieces are concatenated by a keyword on purpose: Robot parses
    ...    "${var}[...]" (a variable immediately followed by a bracket) as ITEM
    ...    ACCESS, not as a literal locator suffix, so the suffix must never
    ...    touch the variable inside a single argument.
    [Arguments]    ${employee_id}

    ${row}=    Catenate    SEPARATOR=
    ...    ${EMPLOYEE_TABLE_ROW}
    ...    [.//div[@role="cell"][normalize-space()="${employee_id}"]]
    RETURN    ${row}

Wait For Employee Row Count
    [Documentation]    Blocks until the Employee List body has EXACTLY ${expected}
    ...    rendered data rows.
    ...
    ...    The table keeps the previous (unfiltered) rows in the DOM until the
    ...    filter request returns, so reading the row count right after the
    ...    Search click can observe a stale result set. This waits on the
    ...    application's own rendered row count instead of a fixed delay: the
    ...    predicate is polled on animation frames and returns the moment the
    ...    list settles on the expected count.
    [Arguments]    ${expected}    ${timeout}=60s

    Wait For Function
    ...    () => document.querySelectorAll('div.oxd-table-body div[role="row"]').length === ${expected}
    ...    timeout=${timeout}
    ...    message=The Employee List did not settle on ${expected} data row(s) within ${timeout}.

Verify Employee Row Matches Id
    [Documentation]    Asserts the filtered result set contains EXACTLY ONE row
    ...    and that the row carries the searched Employee Id and the expected
    ...    last name.
    ...
    ...    The row count is asserted because a matching row can also be present
    ...    in the unfiltered list: without the count, a filter that never applied
    ...    would still satisfy a "the row is visible" check (the shared demo
    ...    holds hundreds of records).
    [Arguments]    ${employee_id}    ${expected_last_name}

    Wait For Employee Row Count    1

    ${row}=    Employee Row Locator    ${employee_id}

    Wait For Elements State    ${row}    visible    timeout=60s

    ${row_count}=    Get Element Count    ${EMPLOYEE_TABLE_ROW}
    Should Be Equal As Integers
    ...    ${row_count}
    ...    1
    ...    msg=The Employee Id filter returned ${row_count} rows instead of the single row for ${employee_id}.

    # Column 4 is Last Name (1 checkbox, 2 Id, 3 First & Middle, 4 Last), so the
    # assertion reads the field the update step changes.
    Wait For Elements State
    ...    ${row}//div[@role="cell"][normalize-space()="${expected_last_name}"]
    ...    visible
    ...    timeout=30s

Open Employee Details From Employee List
    [Documentation]    Opens the Personal Details page of the filtered employee
    ...    through the row's edit action, so the update step exercises the real
    ...    list -> record navigation instead of a reconstructed URL.
    [Arguments]    ${employee_id}

    ${row}=    Employee Row Locator    ${employee_id}
    ${row_edit}=    Set Variable
    ...    ${row}//button[.//i[contains(@class,"bi-pencil-fill")]]

    Wait For Elements State    ${row_edit}    visible    timeout=60s
    Click    ${row_edit}

    Wait For Application Ready    ${PERSONAL_DETAILS_HEADING}
    Wait For No Loading Overlay    timeout=60s
    Wait For Personal Details Form To Be Populated

Wait For Personal Details Form To Be Populated
    [Documentation]    Blocks until the Personal Details form actually carries the
    ...    employee record, not merely its rendered shell.
    ...
    ...    Live evidence (OrangeHRM 5.9.1): a fraction of a second after the save
    ...    navigates, the page renders every input as an existing, VISIBLE node
    ...    with an empty value ("Employee Id" = "", "Employee Full Name" = ""),
    ...    and the values arrive a few seconds later (observed "LC16965222" after
    ...    the wait). Gating on the Employee Id field's VALUE makes the capture
    ...    and the update deterministic instead of racing the details GET, and it
    ...    uses the application's own signal with no fixed sleep.
    ${script}=    Catenate    SEPARATOR=
    ...    () => Array.from(document.querySelectorAll('.oxd-input-group')).some((group) => {
    ...    const label = group.querySelector('label');
    ...    const input = group.querySelector('input');
    ...    return !!label && !!input
    ...    && label.textContent.replace(/\\s+/g, ' ').trim() === 'Employee Id'
    ...    && (input.value || '').trim() !== '';
    ...    })
    Wait For Function
    ...    ${script}
    ...    timeout=${PERSONAL_DETAILS_LOAD_TIMEOUT}
    ...    message=The Personal Details form never populated the Employee Id field within ${PERSONAL_DETAILS_LOAD_TIMEOUT}.

Capture Employee Id From Personal Details
    [Documentation]    Reads the Employee Id the application persisted and returns
    ...    it. The lifecycle suite reuses this captured value for every later
    ...    search, update and delete, so no step depends on a hardcoded Id.
    ...
    ...    Get Property (not Get Attribute) is used on purpose: the input's value
    ...    lives in the DOM property, and getAttribute("value") returns null for
    ...    a value that was set through the property.
    Wait For Application Ready    ${PERSONAL_DETAILS_HEADING}
    Wait For Elements State    ${EMPLOYEE_ID_INPUT}    visible    timeout=60s
    Wait For Personal Details Form To Be Populated

    ${employee_id}=    Get Property    ${EMPLOYEE_ID_INPUT}    value
    RETURN    ${employee_id}

Update Employee Last Name In Personal Details
    [Documentation]    Changes the last name on Personal Details and blocks until
    ...    the application confirms the update with its own success toast.
    [Arguments]    ${last_name}

    # The details GET can still be in flight here; typing before it lands would
    # be overwritten by the arriving record with no error at all.
    Wait For Personal Details Form To Be Populated
    Wait For No Loading Overlay    timeout=60s
    Wait For Elements State
    ...    ${PERSONAL_DETAILS_LAST_NAME_INPUT}
    ...    visible
    ...    timeout=30s
    Fill Text    ${PERSONAL_DETAILS_LAST_NAME_INPUT}    ${last_name}

    # Clicking Save renders a form loader over the form, so the click is only
    # issued once the form is clear and is followed by the application's own
    # confirmation. The loader can appear after the click, which is why the
    # toast is awaited first and the overlay is only cleaned up afterwards.
    Wait For No Loading Overlay    timeout=60s
    Click    ${PERSONAL_DETAILS_SAVE_BUTTON}

    Wait For Elements State
    ...    ${UPDATE_SUCCESS_TOAST}
    ...    visible
    ...    timeout=60s
    Wait For No Loading Overlay    timeout=60s

Verify Personal Details Last Name
    [Documentation]    Asserts the last name input currently shows the expected
    ...    value. Used both right after the save and after a full reload, so the
    ...    second call proves the value was persisted server-side rather than
    ...    left behind in the DOM by the keystrokes of the update step.
    [Arguments]    ${expected_last_name}

    Wait For Elements State
    ...    ${PERSONAL_DETAILS_LAST_NAME_INPUT}
    ...    visible
    ...    timeout=60s

    # After a reload the field is rendered empty and populated by the details
    # GET, so the assertion must wait for the value to arrive; otherwise a
    # correct update reads as an empty field.
    ${script}=    Set Variable
    ...    () => { const input = document.querySelector('input[name="lastName"]'); return !!input && (input.value || '').trim() !== ''; }
    Wait For Function
    ...    ${script}
    ...    timeout=${PERSONAL_DETAILS_LOAD_TIMEOUT}
    ...    message=The Personal Details last name field never populated within ${PERSONAL_DETAILS_LOAD_TIMEOUT}.

    ${actual_last_name}=    Get Property    ${PERSONAL_DETAILS_LAST_NAME_INPUT}    value
    Should Be Equal As Strings
    ...    ${actual_last_name}
    ...    ${expected_last_name}
    ...    msg=Personal Details shows last name '${actual_last_name}' instead of '${expected_last_name}'.

Reload Personal Details
    [Documentation]    Reloads the current Personal Details page so a subsequent
    ...    value assertion is answered by the server, not by the input the update
    ...    step left in the DOM.
    Reload    waitUntil=commit
    Wait For Application Ready    ${PERSONAL_DETAILS_HEADING}
    Wait For No Loading Overlay    timeout=60s

Delete Employee By Id
    [Documentation]    Deletes the filtered employee through the row's delete
    ...    action and confirms the application's delete dialog.
    [Arguments]    ${employee_id}

    ${row}=    Employee Row Locator    ${employee_id}
    ${row_delete}=    Set Variable
    ...    ${row}//button[.//i[contains(@class,"bi-trash")]]

    Wait For Elements State    ${row_delete}    visible    timeout=60s
    Click    ${row_delete}

    # Deleting is irreversible on the shared demo, so both the exact dialog
    # title and the confirm control must be present before the destructive click
    # is issued. "Yes, Delete" is the only irreversible control in the dialog.
    Wait For Elements State    ${DELETE_DIALOG_TEXT}    visible    timeout=30s
    Wait For Elements State    ${DELETE_CONFIRM_YES}    visible    timeout=30s
    Click    ${DELETE_CONFIRM_YES}

Verify Employee Deleted Successfully
    [Documentation]    Asserts the application confirmed the delete.
    Wait For Elements State    ${DELETE_SUCCESS_TOAST}    visible    timeout=60s
    Wait For No Loading Overlay    timeout=60s

Verify No Employee Records Found
    [Documentation]    Asserts the Employee Id filter matches no row and that the
    ...    list reports the empty result.
    ...
    ...    Both halves are required. The demo renders the empty state OUTSIDE the
    ...    table (it replaces the record count in the filter toolbar and emits an
    ...    info toast) while the table body is emptied, so the empty-state marker
    ...    proves a search actually completed, and the zero row counts prove that
    ...    search returned nothing.
    [Arguments]    ${employee_id}

    Wait For Elements State    ${NO_RECORDS_TEXT}    visible    timeout=60s

    ${total_rows}=    Get Element Count    ${EMPLOYEE_TABLE_ROW}
    Should Be Equal As Integers
    ...    ${total_rows}
    ...    0
    ...    msg=The Employee List still renders ${total_rows} row(s) after the search returned no records.

    ${row}=    Employee Row Locator    ${employee_id}
    ${row_count}=    Get Element Count    ${row}
    Should Be Equal As Integers
    ...    ${row_count}
    ...    0
    ...    msg=A row for ${employee_id} is still present in the Employee List after deletion.
