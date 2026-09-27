*** Settings ***
Library    Browser

*** Variables ***
# Application loading overlays.
#
# These are the loader/overlay elements the application renders while an
# asynchronous operation (page bootstrap, save, validation) is still running.
# They are removed from the DOM (or switched to display:none) once the
# operation settles, so "present" is a precise readiness signal.
#
# .oxd-form-loader / .oxd-loading-spinner-container cover the form itself
# (position:absolute, z-index:200, pointer-events:auto) and therefore
# intercept pointer events aimed at the form controls underneath them.
# .oxd-overlay is the full-layout overlay and stays in the DOM while idle,
# hidden behind the oxd-overlay--hide modifier class.
${LOADING_OVERLAY}    .oxd-form-loader, .oxd-loading-spinner-container, .oxd-overlay:not(.oxd-overlay--hide)

*** Keywords ***
Start Browser
    [Arguments]    ${browser}=chromium    ${headless}=True
    New Browser    ${browser}    headless=${headless}

Start Isolated Context
    New Context
    Set Browser Timeout    60 seconds

Open Page
    [Arguments]    ${url}
    New Page    ${url}    wait_until=commit

Stop Browser
    Close Browser

Stop Isolated Context
    Close Context

Close Current Page
    Close Page

Get Visible Loading Overlays
    [Documentation]    Returns the class names of every loading overlay that is
    ...    currently blocking the page. An overlay counts as blocking when it is
    ...    present in the DOM and neither hidden nor collapsed. Returns an empty
    ...    list when the page is settled.
    ${script}=    Catenate    SEPARATOR=
    ...    () => Array.from(document.querySelectorAll('${LOADING_OVERLAY}'))
    ...    .filter((element) => {
    ...    const style = window.getComputedStyle(element);
    ...    return style.display !== 'none'
    ...    && style.visibility !== 'hidden'
    ...    && style.pointerEvents !== 'none'
    ...    && (element.offsetWidth > 0 || element.offsetHeight > 0);
    ...    })
    ...    .map((element) => element.getAttribute('class') || element.tagName)
    ${overlays}=    Evaluate JavaScript    ${EMPTY}    ${script}
    RETURN    ${overlays}

Wait For No Loading Overlay
    [Documentation]    Blocks until no loading overlay is covering the page, so a
    ...    subsequent interaction cannot be swallowed by an in-flight request.
    ...    Polled by Playwright on every animation frame, so it returns as soon as
    ...    the application settles and never sleeps for a fixed period. Fails when
    ...    an overlay is still blocking the page after ${timeout}; call
    ...    Get Visible Loading Overlays to report which overlay is responsible.
    [Arguments]    ${timeout}=60s
    ${script}=    Catenate    SEPARATOR=
    ...    () => Array.from(document.querySelectorAll('${LOADING_OVERLAY}'))
    ...    .every((element) => {
    ...    const style = window.getComputedStyle(element);
    ...    return !(style.display !== 'none'
    ...    && style.visibility !== 'hidden'
    ...    && style.pointerEvents !== 'none'
    ...    && (element.offsetWidth > 0 || element.offsetHeight > 0));
    ...    })
    Wait For Function
    ...    ${script}
    ...    timeout=${timeout}
    ...    message=Loading overlay is still blocking the page after ${timeout}
