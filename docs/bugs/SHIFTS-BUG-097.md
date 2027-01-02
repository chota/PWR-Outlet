# SHIFTS-BUG-097

## What happened

The report 268 `GetReportJSON` call sent unquoted `scopeCode`, `scopeDesc`, and `dateOptionName`, and dates such as `1/1/2027`. The Nov 24 capture quotes every string, uses single-quoted ISO dates, and sends a fixed query order.

## Fix

Every remaining `GetReportJSON` call builds that query as text, with the captured percent-encoding. The request uses the captured Accept, Content-Type, X-Requested-With, and Referer `MobileKeys.aspx?RPT=4&RGID=2`.

The Nov 24 capture shows `RequestVerificationToken` is present and set by the page's JavaScript, not a cookie. It does not name the JavaScript variable. The app reads the token from the `RPT=4&RGID=2` page HTML, from `PwrCSRFToken` or the hidden `__RequestVerificationToken` input, the same page-token path already used for other XHR calls. If that page has no token, the read fails with `PWR page token was missing` and the token value is not logged.

Diagnostics for 268 say `shape matches capture, unproven live`.

## Tests

- `testGetReportJSON268QueryMatchesCapture`
- `testGetReportJSON268SendsCapturedHeadersAndKeysPageToken`
- `testGetReportJSON268MissingTokenShowsPlainReason`
