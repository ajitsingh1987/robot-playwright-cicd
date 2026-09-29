*** Settings ***
Library    Browser
Variables    ../variables/urls.py
Resource    ../resources/browser.resource

*** Variables ***
${LOGIN_USERNAME}       input[name="username"]
${LOGIN_PASSWORD}       input[name="password"]
${LOGIN_BUTTON}         //button[normalize-space()="Login"]
${DASHBOARD_HEADING}    //h6[normalize-space()="Dashboard"]
${LOGIN_ERROR}          //p[normalize-space()="Invalid credentials"]

*** Keywords ***
Go To OrangeHRM Login Page
    Open Page    ${ORANGEHRM_LOGIN_URL}
    Wait Until Login Page Is Ready

Wait Until Login Page Is Ready
    # The login form is purely client-rendered: the server ships only a ~3.4 KB
    # shell whose <div id="app"> holds an unrendered <auth-login> element, and
    # the form appears only once the Vue bundles mount. document.readyState and
    # "#app has children" both fire before the form exists, and the application
    # renders no loader to wait on, so the form's own presence is the only
    # trustworthy readiness signal.
    #
    # The application also fails silently: a hung or aborted bundle leaves the
    # correct page title with a blank body, zero .orangehrm/.oxd elements and no
    # error text, and that state never resolves. Gating on the username field
    # with a bounded reload retry recovers that stall instead of failing the
    # test on a page that can no longer change.
    Wait For Application Ready    ${LOGIN_USERNAME}

    # The username, password field and Login button mount in the same tick, so
    # these are presence confirmations rather than independent waits; they keep
    # a real failure reported against the specific missing control.
    Wait For Elements State    ${LOGIN_PASSWORD}    visible    timeout=${BOOTSTRAP_POLL_BUDGET}
    Wait For Elements State    ${LOGIN_BUTTON}    visible    timeout=${BOOTSTRAP_POLL_BUDGET}

Open Login Page And Wait For Username Field
    Go To OrangeHRM Login Page

Enter Username
    [Arguments]    ${username}
    Wait For Elements State    ${LOGIN_USERNAME}    visible    timeout=30s
    Fill Text    ${LOGIN_USERNAME}    ${username}

Enter Password
    [Arguments]    ${password}
    Wait For Elements State    ${LOGIN_PASSWORD}    visible    timeout=30s
    Fill Secret    ${LOGIN_PASSWORD}    $password

Click Login
    Wait For Elements State    ${LOGIN_BUTTON}    visible    timeout=30s
    Click    ${LOGIN_BUTTON}

Login With Credentials
    [Arguments]    ${username}    ${password}

    # Always establish a deterministic login-page state.
    Go To OrangeHRM Login Page

    # Enter credentials only after the page is ready.
    Enter Username    ${username}
    Enter Password    ${password}

    # Submit only after the login button is available.
    Click Login

Wait Until Dashboard Is Ready
    # The dashboard is reached by SPA navigation, but it is still the same
    # client-rendered bundle: a stalled bootstrap there looks exactly like the
    # login stall (correct URL, blank body, no loader), so it gets the same
    # recovering readiness wait. A reload re-requests the dashboard route, which
    # is safe because it preserves the authenticated session cookie.
    Wait For Application Ready    ${DASHBOARD_HEADING}

Verify Dashboard Page Contains
    [Arguments]    ${expected_dashboard_text}

    ${dashboard_locator}=    Set Variable
    ...    //h6[normalize-space()="${expected_dashboard_text}"]

    # Wait for the actual application state, not an arbitrary sleep.
    Wait For Elements State    ${dashboard_locator}    visible    timeout=90s

    ${url}=    Get Url
    Should Contain    ${url}    /dashboard

Verify Error Message Contains
    [Arguments]    ${expected_error}
    Wait For Elements State
    ...    //p[normalize-space()="${expected_error}"]
    ...    visible
    ...    timeout=30s

Verify Required Field Message For Username
    Wait For Elements State
    ...    //input[@name="username"]/ancestor::div[contains(@class,"oxd-input-group")]//span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Required Field Message For Password
    Wait For Elements State
    ...    //input[@name="password"]/ancestor::div[contains(@class,"oxd-input-group")]//span[normalize-space()="Required"]
    ...    visible
    ...    timeout=30s

Verify Two Required Field Messages
    Verify Required Field Message For Username
    Verify Required Field Message For Password

Verify Login Page Displayed
    Wait Until Login Page Is Ready

    ${url}=    Get Url
    Should Contain    ${url}    /auth/login

Verify Redirected To Login Page
    Wait Until Login Page Is Ready

    ${url}=    Get Url
    Should Contain    ${url}    /auth/login

Verify OrangeHRM Login Branding
    Wait For Elements State    img[alt="company-branding"]    visible    timeout=30s

    ${title}=    Get Text    h5.orangehrm-login-title
    Should Be Equal    ${title}    Login

Password Field Should Be Masked
    Wait For Elements State    ${LOGIN_PASSWORD}    visible    timeout=30s

    ${type}=    Get Attribute    ${LOGIN_PASSWORD}    type
    Should Be Equal    ${type}    password

Navigate To Admin Page
    Wait For Elements State    //a[normalize-space()="Admin"]    visible    timeout=60s
    Click    //a[normalize-space()="Admin"]

Verify Admin Page Displayed
    Wait For Application Ready    //h5[normalize-space()="System Users"]

    ${url}=    Get Url
    Should Contain    ${url}    /admin/viewSystemUsers
