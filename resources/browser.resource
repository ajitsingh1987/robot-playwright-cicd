*** Settings ***
Library    Browser
Library    Collections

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

# ── Application bootstrap budgets ──────────────────────────────
#
# The application is a client-rendered SPA: the server returns a ~3.4 KB shell
# containing only <div id="app"><auth-login ...> and the real form is injected
# by JavaScript after the bundles load. Measured healthy bootstrap is
# 2.5s-8.6s (median ~4.2s), so the per-attempt budget below is roughly 2x the
# slowest healthy render.
#
# The application also fails SILENTLY. When a bundle is hung or aborted the
# page stays on the correct title with a completely blank body, zero
# .orangehrm/.oxd elements and no error banner, spinner or overlay of any kind,
# so a stall can only be detected by timeout and can never self-heal. A reload
# in the same tab recovered 6 of 6 such stalls on the FIRST attempt.
#
# ${BOOTSTRAP_POLL_BUDGET} is therefore deliberately NOT the old 60s: a hard
# stall never resolves on its own, so a long wait only delays the failure. The
# budget bounds the per-attempt poll; the attempts bound the total cost.
${BOOTSTRAP_POLL_BUDGET}     15s
${BOOTSTRAP_MAX_ATTEMPTS}    3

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

Get Page Bootstrap State
    [Documentation]    Returns a compact, one-line description of the page's
    ...    bootstrap state: the document readyState, the number of rendered
    ...    application elements (.orangehrm/.oxd) and the length of the visible
    ...    body text.
    ...
    ...    This is the evidence that distinguishes "the application is still
    ...    booting" from "the application failed to boot". A healthy render has
    ...    readyState 'complete', a non-zero application element count and a
    ...    non-empty body. The observed silent stall has readyState
    ...    'loading' or 'complete' with a ZERO application element count and an
    ...    empty body, so a stalled page is never mistaken for a ready one.
    ${script}=    Catenate    SEPARATOR=
    ...    () => {
    ...    const app = document.querySelectorAll(
    ...    '[class*="orangehrm"], [class*="oxd"]'
    ...    ).length;
    ...    return 'readyState=' + document.readyState
    ...    + ' appElements=' + app
    ...    + ' bodyTextLength=' + document.body.innerText.trim().length
    ...    + ' url=' + location.pathname;
    ...    }
    ${state}=    Evaluate JavaScript    ${EMPTY}    ${script}
    RETURN    ${state}

Wait For Application Ready
    [Documentation]    Blocks until ${locator} is visible, and recovers from a
    ...    silent application-bootstrap stall by reloading the CURRENT page and
    ...    polling again, bounded by ${attempts}.
    ...
    ...    The application renders no loader, spinner or overlay during
    ...    bootstrap, and a stalled bootstrap leaves a blank page that never
    ...    changes, so the only correct signal is the caller's own content
    ...    locator and the only correct recovery is a reload. A single reload
    ...    recovered 6 of 6 observed stalls, so the retry engages only after the
    ...    healthy-render budget is exhausted and never masks a real assertion
    ...    failure: when every attempt is exhausted the keyword fails with the
    ...    bootstrap state of the last attempt as evidence.
    ...
    ...    No fixed sleep is used. Each attempt is a real Playwright poll that
    ...    returns the moment the locator appears.
    [Arguments]    ${locator}    ${budget}=${BOOTSTRAP_POLL_BUDGET}    ${attempts}=${BOOTSTRAP_MAX_ATTEMPTS}
    # The default budgets arrive as Robot strings, so the bound is converted to
    # an integer before it is used for arithmetic and comparison.
    ${max_attempts}=    Convert To Integer    ${attempts}
    ${attempt_limit}=    Evaluate    ${max_attempts} + 1

    FOR    ${attempt}    IN RANGE    1    ${attempt_limit}
        ${ready}=    Run Keyword And Return Status
        ...    Wait For Elements State
        ...    ${locator}
        ...    visible
        ...    timeout=${budget}

        IF    ${ready}
            IF    ${attempt} > 1
                Log
                ...    Application became ready on bootstrap attempt ${attempt} of ${max_attempts}.
            END
            RETURN
        END

        ${state}=    Get Page Bootstrap State
        Log
        ...    Bootstrap attempt ${attempt} of ${max_attempts} did not render ${locator} within ${budget}. Page state: ${state}

        IF    ${attempt} < ${max_attempts}
            # The stalled page can never resolve on its own, so the recovery is a
            # reload of the same tab rather than another wait. "commit" is used so
            # the reload itself is not gated on the same stalled bootstrap.
            Reload    waitUntil=commit
        END
    END

    ${final_state}=    Get Page Bootstrap State
    Fail
    ...    The application never rendered ${locator} after ${max_attempts} bootstrap attempts. Last observed page state: ${final_state}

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
