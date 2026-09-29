*** Settings ***
Library    Browser
Variables    ../variables/urls.py
Variables    ../data/orangehrm_employee_data.py
Resource    ../resources/browser.resource

*** Variables ***
${EMPLOYEE_FORM_SCOPE}          //div[contains(@class,"orangehrm-employee-form")]

${FIRST_NAME_INPUT}             input[name="firstName"]
${MIDDLE_NAME_INPUT}            input[name="middleName"]
${LAST_NAME_INPUT}              input[name="lastName"]

${EMP_ID_INPUT}                 ${EMPLOYEE_FORM_SCOPE}//*[contains(@class,"oxd-input-group")][.//label[normalize-space()="Employee Id"]]//input
${USERNAME_INPUT}               ${EMPLOYEE_FORM_SCOPE}//*[contains(@class,"oxd-input-group")][.//label[normalize-space()="Username"]]//input
${PASSWORD_INPUT}               ${EMPLOYEE_FORM_SCOPE}//*[contains(@class,"oxd-input-group")][.//label[normalize-space()="Password"]]//input
${CONFIRM_PASSWORD_INPUT}       ${EMPLOYEE_FORM_SCOPE}//*[contains(@class,"oxd-input-group")][.//label[normalize-space()="Confirm Password"]]//input

${CREATE_LOGIN_TOGGLE}          css=.orangehrm-employee-form .oxd-switch-wrapper label .oxd-switch-input
${CREATE_LOGIN_CHECKBOX}        css=.orangehrm-employee-form .oxd-switch-wrapper label input[type="checkbox"]
${SAVE_BUTTON}                  //button[normalize-space()="Save"]

${ADD_EMPLOYEE_HEADING}         //h6[normalize-space()="Add Employee"]
${PERSONAL_DETAILS_HEADING}     //h6[normalize-space()="Personal Details"]

${EMPLOYEE_INFORMATION_HEADING}    //h5[normalize-space()="Employee Information"]
${SEARCH_BUTTON}                //button[normalize-space()="Search"]

${ADD_EMPLOYEE_PATH}            /pim/addEmployee
${FIELD_MESSAGE}                .oxd-input-group__message
${INPUT_GROUP}                  .oxd-input-group
${USERNAME_FIELD_LABEL}         Username
${USERNAME_TAKEN_MESSAGE}       Username already exists
${EMPLOYEE_FORM_CSS}            .orangehrm-employee-form
# Number of consecutive animation frames a rejection must be observed on before
# it is accepted as real. The predicate is polled once per frame, so this is a
# frame-based re-check, not a fixed sleep.
${REJECTION_PERSISTENCE_FRAMES}  2

*** Keywords ***
Go To Add Employee Page
    Open Page    ${ORANGEHRM_BASE_URL}/web/index.php/pim/addEmployee
    Wait Until Add Employee Page Is Ready

Wait Until Add Employee Page Is Ready
    # The form becomes visible before the application finishes bootstrapping it,
    # and the bootstrap renders a .oxd-form-loader over the form that intercepts
    # pointer events. The loader appears while or after the form is rendered, so
    # readiness is only declared once the form is visible AND the overlay that
    # covers it has cleared. Gating on the overlay before the form exists would
    # pass trivially against the empty shell the SPA serves at commit time.
    #
    # Wait For Application Ready is the bootstrap signal here, not a plain
    # Wait For Elements State: a hung or aborted SPA bundle leaves the correct
    # URL with a permanently blank body, so only the heading's own presence
    # distinguishes "still booting" from "failed to boot", and only a reload
    # recovers the stalled case. The field/save/overlay confirmations below stay
    # as they are; they describe the form, not the bootstrap.
    Wait For Application Ready    ${ADD_EMPLOYEE_HEADING}

    Wait For Elements State
    ...    ${FIRST_NAME_INPUT}
    ...    visible
    ...    timeout=60s

    Wait For Elements State
    ...    ${LAST_NAME_INPUT}
    ...    visible
    ...    timeout=60s

    Wait For Elements State
    ...    ${SAVE_BUTTON}
    ...    visible
    ...    timeout=30s

    Wait For No Loading Overlay    timeout=60s

Verify Add Employee Page Displayed
    Wait Until Add Employee Page Is Ready

Enter Employee First Name
    [Arguments]    ${first_name}

    Wait For Elements State
    ...    ${FIRST_NAME_INPUT}
    ...    visible
    ...    timeout=30s

    Fill Text    ${FIRST_NAME_INPUT}    ${first_name}

Enter Employee Middle Name
    [Arguments]    ${middle_name}

    Wait For Elements State
    ...    ${MIDDLE_NAME_INPUT}
    ...    visible
    ...    timeout=30s

    Fill Text    ${MIDDLE_NAME_INPUT}    ${middle_name}

Enter Employee Last Name
    [Arguments]    ${last_name}

    Wait For Elements State
    ...    ${LAST_NAME_INPUT}
    ...    visible
    ...    timeout=30s

    Fill Text    ${LAST_NAME_INPUT}    ${last_name}

Enter Employee Id
    [Arguments]    ${employee_id}

    Wait For Elements State
    ...    ${EMP_ID_INPUT}
    ...    visible
    ...    timeout=30s

    Fill Text    ${EMP_ID_INPUT}    ${employee_id}

Ensure Create Login Details Enabled
    Wait For Elements State
    ...    ${CREATE_LOGIN_TOGGLE}
    ...    visible
    ...    timeout=30s

    # The rendered switch is a decorative SPAN; the authoritative state lives
    # on the real checkbox input inside the switch wrapper. Reading the span's
    # checked property returns undefined, so the toggle must be read via the
    # checkbox input. Get Checkbox State returns a boolean, not a string.
    ${toggle_state}=    Get Checkbox State    ${CREATE_LOGIN_CHECKBOX}

    IF    not ${toggle_state}
        # The switch lives inside the form, so it is covered by the same
        # .oxd-form-loader that intercepts pointer events. Clear the overlay
        # first or the click is swallowed and the login section never opens.
        Wait For No Loading Overlay    timeout=60s
        Click    ${CREATE_LOGIN_TOGGLE}

        Wait For Elements State
        ...    ${USERNAME_INPUT}
        ...    visible
        ...    timeout=30s

        Wait For Elements State
        ...    ${PASSWORD_INPUT}
        ...    visible
        ...    timeout=30s

        Wait For Elements State
        ...    ${CONFIRM_PASSWORD_INPUT}
        ...    visible
        ...    timeout=30s
    END

Enter Employee Username
    [Arguments]    ${username}

    Ensure Create Login Details Enabled

    Fill Text
    ...    ${USERNAME_INPUT}
    ...    ${username}

Enter Employee Password
    [Arguments]    ${password}

    Ensure Create Login Details Enabled

    Fill Secret
    ...    ${PASSWORD_INPUT}
    ...    $password

Enter Confirm Employee Password
    [Arguments]    ${password}

    Ensure Create Login Details Enabled

    Fill Secret
    ...    ${CONFIRM_PASSWORD_INPUT}
    ...    $password

Click Add Employee Save
    [Documentation]    Submits the Add Employee form and synchronizes with the
    ...    save transition before returning.
    ...
    ...    The Save control reports itself visible while the form is still
    ...    covered by the application's save overlay, and a click issued in that
    ...    window is swallowed instead of submitting the form. The form would then
    ...    never produce an outcome and the caller's assertion would wait out its
    ...    full timeout against a page that cannot change any more.
    ...
    ...    The click is therefore only issued once no overlay is blocking the
    ...    form, and the click is followed by a wait for a definite application
    ...    outcome. The retry only engages when NEITHER a navigation NOR a real
    ...    rejection is observed, so a transient or incidental validation
    ...    message can no longer be mistaken for a rejection and short-circuit
    ...    the retry. A click that produces no outcome at all is re-issued,
    ...    bounded by ${max_attempts}, until the application either navigates away
    ...    (accepted) or renders field validation messages (rejected). The test
    ...    assertions are untouched: this only guarantees the submission was
    ...    actually delivered.
    [Arguments]    ${max_attempts}=3    ${transition_timeout}=45s

    ${max_attempts}=    Convert To Integer    ${max_attempts}
    ${attempt_limit}=    Evaluate    ${max_attempts} + 1

    FOR    ${attempt}    IN RANGE    1    ${attempt_limit}
        Wait For No Loading Overlay    timeout=60s
        Wait For Elements State
        ...    ${SAVE_BUTTON}
        ...    visible
        ...    timeout=30s

        # On the final attempt the click is not guarded, so a genuine failure
        # surfaces as a real error instead of being retried away.
        IF    ${attempt} < ${max_attempts}
            Run Keyword And Ignore Error    Click    ${SAVE_BUTTON}
        ELSE
            Click    ${SAVE_BUTTON}
        END

        ${produced_outcome}=    Run Keyword And Return Status
        ...    Wait For Save Transition
        ...    timeout=${transition_timeout}

        IF    ${produced_outcome}
            ${outcome}=    Get Save Transition Outcome
            IF    "${outcome}" == "validated"
                ${reason}=    Capture Save Rejection Reason
                Log
                ...    Save was rejected by the application. Validation messages: ${reason}
            END
            ${confirmation}=    Catenate
            ...    Save submitted on attempt ${attempt} of ${max_attempts} and the application reported ${outcome}.
            Log    ${confirmation}
            RETURN
        END

        ${retry_reason}=    Set Variable
        ...    Save attempt ${attempt} of ${max_attempts} produced neither a navigation nor a validation message; the submit was not delivered. Re-issuing the click.
        Log    ${retry_reason}
    END

    Fail
    ...    The Save click produced neither a navigation nor a validation message
    ...    within ${max_attempts} attempts.

Get Save Transition Script
    [Documentation]    Builds the predicate that reports how the application
    ...    responded to the last submitted Add Employee form. Returns
    ...    'transitioned' when the application has navigated away from the form
    ...    (the save was accepted).
    ...
    ...    'validated' is returned ONLY when the rejection is real, never on the
    ...    mere presence of a message container. A rejection requires one of:
    ...
    ...    1. The Username input group's scoped "${USERNAME_TAKEN_MESSAGE}"
    ...       validation, matched by label so it cannot be confused with any
    ...       other field.
    ...    2. A ${FIELD_MESSAGE} carrying NON-EMPTY text that belongs to an
    ...       input group the Add Employee form itself owns (inside
    ...       ${EMPLOYEE_FORM_CSS}). The original predicate counted any message
    ...       container anywhere in the document, including the empty
    ...       containers the application renders as form markup, which is what
    ...       let an incidental container be read as a rejection. A populated
    ...       group is a sufficient signal, but it is deliberately not a
    ...       necessary one: required-field validation renders its message on a
    ...       field that is still empty, so requiring a value would discard the
    ...       legitimate "Required" rejections.
    ...    3. That evidence must survive a second, independent evaluation. The
    ...       predicate is polled on animation frames, so a rejection only counts
    ...       once it has been observed on ${REJECTION_PERSISTENCE_FRAMES}
    ...       consecutive frames. This is a deterministic re-check tied to real
    ...       rendering frames and uses no fixed sleep.
    ...
    ...    A transient, empty or out-of-form message therefore leaves the
    ...    predicate falsy, so the caller keeps waiting and its bounded retry can
    ...    still re-issue the click instead of reporting a rejection that never
    ...    happened. Before any of this the predicate returns ${fallback}.
    [Arguments]    ${fallback}=
    ${script}=    Catenate    SEPARATOR=
    ...    () => {
    ...    if (!location.pathname.includes('${ADD_EMPLOYEE_PATH}')) { return 'transitioned'; }
    ...    const form = document.querySelector('${EMPLOYEE_FORM_CSS}');
    ...    if (!form) { window.qaRejectionFrames = 0; return '${fallback}'; }
    ...    const groups = Array.from(form.querySelectorAll('${INPUT_GROUP}'));
    ...    const rejected = groups.filter((group) => {
    ...    const message = group.querySelector('${FIELD_MESSAGE}');
    ...    return !!message && message.textContent.trim() !== '';
    ...    });
    ...    const usernameTaken = groups.some((group) => {
    ...    const label = group.querySelector('label');
    ...    return !!label
    ...    && label.textContent.replace(/\\s+/g, ' ').trim() === '${USERNAME_FIELD_LABEL}'
    ...    && group.textContent.includes('${USERNAME_TAKEN_MESSAGE}');
    ...    });
    ...    if (!usernameTaken && rejected.length === 0) {
    ...    window.qaRejectionFrames = 0;
    ...    return '${fallback}';
    ...    }
    ...    window.qaRejectionFrames = (window.qaRejectionFrames || 0) + 1;
    ...    if (window.qaRejectionFrames < ${REJECTION_PERSISTENCE_FRAMES}) { return '${fallback}'; }
    ...    return 'validated';
    ...    }
    RETURN    ${script}

Get Save Transition Outcome
    [Documentation]    Reports the application's current response to the last
    ...    submitted Add Employee form without waiting: 'transitioned',
    ...    'validated', or 'pending'.
    ${script}=    Get Save Transition Script    pending
    ${outcome}=    Evaluate JavaScript    ${EMPTY}    ${script}
    RETURN    ${outcome}

Get Employee Form Validation Messages
    [Documentation]    Returns the application's own words for why it rejected
    ...    the last submitted Add Employee form, as 'Label -> message' pairs
    ...    joined by ' | '. Returns an empty string when the form carries no
    ...    populated validation message.
    ...
    ...    This is the evidence for a rejected save. Without it a rejection
    ...    surfaces only as the downstream success assertion timing out on a
    ...    page that can no longer change, which hides the actual cause (for
    ...    example an unrelated "Employee Id already exists" from the shared
    ...    auto-increment). Scoped to ${EMPLOYEE_FORM_CSS} so a message from any
    ...    other part of the layout cannot be reported as the form's verdict.
    ${script}=    Catenate    SEPARATOR=
    ...    () => {
    ...    const form = document.querySelector('${EMPLOYEE_FORM_CSS}');
    ...    if (!form) { return ''; }
    ...    return Array.from(form.querySelectorAll('${INPUT_GROUP}'))
    ...    .map((group) => {
    ...    const message = group.querySelector('${FIELD_MESSAGE}');
    ...    if (!message) { return ''; }
    ...    const text = message.textContent.replace(/\\s+/g, ' ').trim();
    ...    if (text === '') { return ''; }
    ...    const label = group.querySelector('label');
    ...    const name = label
    ...    ? label.textContent.replace(/\\s+/g, ' ').trim()
    ...    : '(unlabelled field)';
    ...    return name + ' -> ' + text;
    ...    })
    ...    .filter((entry) => entry !== '')
    ...    .join(' | ');
    ...    }
    ${messages}=    Evaluate JavaScript    ${EMPTY}    ${script}
    RETURN    ${messages}

Capture Save Rejection Reason
    [Documentation]    Reads the application's rejection reason and records it
    ...    for the success assertion. Run before returning from a save that the
    ...    application classified as 'validated', so a save the application
    ...    refused is reported with its actual cause instead of an opaque
    ...    navigation timeout.
    ${reason}=    Get Employee Form Validation Messages
    Set Test Variable    ${SAVE_REJECTION_REASON}    ${reason}
    RETURN    ${reason}

Wait For Save Transition
    [Documentation]    Blocks until the application has committed to an outcome
    ...    for the last submitted Add Employee form: it either navigated away from
    ...    the form, which means the save was accepted, or it rendered a real
    ...    field validation message, which means the save was rejected. See
    ...    Get Save Transition Script for what qualifies as a real rejection.
    ...    Fails when neither happens within ${timeout}, which is what lets the
    ...    caller's bounded retry re-issue the click.
    [Arguments]    ${timeout}=45s
    ${script}=    Get Save Transition Script
    Wait For Function
    ...    ${script}
    ...    timeout=${timeout}
    ...    message=Save produced neither a navigation nor a validation message after ${timeout}

Verify Employee Saved Successfully
    [Documentation]    Asserts the application accepted the Add Employee save:
    ...    the Personal Details page is shown and the URL carries the personal
    ...    details route.
    ...
    ...    The 90s wait and the URL assertion are unchanged. What changes is only
    ...    the failure message: when the wait expires the reason the application
    ...    recorded for refusing the save is reported, so a rejected save is
    ...    diagnosable instead of surfacing as a bare navigation timeout. The
    ...    assertions themselves are neither relaxed nor shortened.
    ${saved}=    Run Keyword And Return Status
    ...    Wait For Elements State
    ...    ${PERSONAL_DETAILS_HEADING}
    ...    visible
    ...    timeout=90s

    IF    not ${saved}
        ${reason}=    Get Variable Value    ${SAVE_REJECTION_REASON}    ${EMPTY}
        ${detail}=    Set Variable
        ...    The application rejected the Add Employee save and never navigated to Personal Details.
        IF    "${reason}" != "${EMPTY}"
            ${detail}=    Catenate
            ...    The application rejected the Add Employee save and never navigated to Personal Details. Its validation messages were: ${reason}
        END
        Fail    ${detail}
    END

    ${url}=    Get Url
    Should Contain
    ...    ${url}
    ...    /web/index.php/pim/viewPersonalDetails/empNumber/

Verify Required First Name Message
    Wait For Elements State
    ...    //input[@name="firstName"]/../following-sibling::span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Required Last Name Message
    Wait For Elements State
    ...    //input[@name="lastName"]/../following-sibling::span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Required Username Message
    Wait For Elements State
    ...    ${USERNAME_INPUT}/ancestor::*[contains(@class,"oxd-input-group")]//span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Required Password Message
    Wait For Elements State
    ...    ${PASSWORD_INPUT}/ancestor::*[contains(@class,"oxd-input-group")]//span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Passwords Do Not Match Message
    Wait For Elements State
    ...    ${CONFIRM_PASSWORD_INPUT}/ancestor::*[contains(@class,"oxd-input-group")]//span[normalize-space()="Passwords do not match"]
    ...    visible
    ...    timeout=30s

Verify Username Already Exists Message
    Wait For Elements State
    ...    ${USERNAME_INPUT}/ancestor::*[contains(@class,"oxd-input-group")]//span[normalize-space()="Username already exists"]
    ...    visible
    ...    timeout=30s

Verify Weak Password Message
    [Arguments]    ${expected_hint}

    Wait For Elements State
    ...    ${PASSWORD_INPUT}/ancestor::*[contains(@class,"oxd-input-group")]//span[normalize-space()="${expected_hint}"]
    ...    visible
    ...    timeout=30s

Verify Employee Not Saved
    ${url}=    Get Url

    Should Contain
    ...    ${url}
    ...    /web/index.php/pim/addEmployee

    Wait For Elements State
    ...    ${PERSONAL_DETAILS_HEADING}
    ...    hidden
    ...    timeout=30s

Verify Employee Present In Employee List
    [Arguments]    ${first_name}    ${last_name}

    Open Page
    ...    ${ORANGEHRM_BASE_URL}/web/index.php/pim/viewEmployeeList

    Wait For Elements State
    ...    ${EMPLOYEE_INFORMATION_HEADING}
    ...    visible
    ...    timeout=60s

    ${employee_search}=    Set Variable    input[placeholder="Type for hints..."] >> nth=0

    Wait For Elements State
    ...    ${employee_search}
    ...    visible
    ...    timeout=30s

    Fill Text
    ...    ${employee_search}
    ...    ${first_name} ${last_name}

    Wait For Elements State
    ...    //div[contains(@class,"oxd-autocomplete-dropdown")]//*[@role="option"][normalize-space()="${first_name} ${last_name}"]
    ...    visible
    ...    timeout=60s

    Click
    ...    //div[contains(@class,"oxd-autocomplete-dropdown")]//*[@role="option"][normalize-space()="${first_name} ${last_name}"]

    Wait For Elements State
    ...    ${SEARCH_BUTTON}
    ...    visible
    ...    timeout=30s

    Click    ${SEARCH_BUTTON}

    Wait For Elements State
    ...    //div[contains(@class,"oxd-table")]//*[contains(@class,"oxd-table-cell")][normalize-space()="${first_name}"]
    ...    visible
    ...    timeout=60s

    Wait For Elements State
    ...    //div[contains(@class,"oxd-table")]//*[contains(@class,"oxd-table-cell")][normalize-space()="${last_name}"]
    ...    visible
    ...    timeout=60s