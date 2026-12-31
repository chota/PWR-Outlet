# SHIFTS-BUG-086

## What happened

`testSlowReadAcrossSignOutSendsNothingFurtherAndEndsSignedOut` waited for any request whose URL contained `RPT=747`. Sign-in already follows a redirect to that page, so the wait could finish before the Sales read started. The test then failed when that later read was counted as a request after sign-out.

## Fix

The fake server holds the Sales read until the test releases it. The test waits for the exact Sales request: `GET /PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1` with the XHR header. Sign-in's redirect to the same path does not match, because that request is not an XHR. The wait uses the request event, not a sleep.

## App audit

`PWRNativeSession.scopedRequestCount()` counted any recorded URL containing `RPT=747`. That URL is also the sign-in landing page. The count now requires an XHR request whose path and query are exactly the Sales page.

No other app request match treated a sign-in request as a report read.

## Tests

`ShiftBug069Tests.testSlowReadAcrossSignOutSendsNothingFurtherAndEndsSignedOut`
