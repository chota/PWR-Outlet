# SHIFTS-BUG-090

## What happened

A Sales GET landed on `/PWR/Login.aspx`. The app still logged the Sales page as proven and continued. Logout later returned 401.

## Fix

A report response whose final URL or body is the login page counts as session expired. Keys, Sales, and later report reads use that check. One quiet re-login is allowed per idle logout, then the read is retried once. A successful read resets the counter. If the retry still lands on the login page, the result is `Signed out of PWR` plus the plain reason. A login page is not parsed as report data. After the user signs out, no silent sign-in runs, and an in-flight read cannot sign in again.

## Tests

- `testLoginLandingRelogsInOnceAndRetriesSales`
- `testSecondLoginLandingShowsSignedOutOfPWR`
- `testUserSignOutDoesNotReloginOnSalesRead`
- `testKeysLoginLandingRelogsInOnce`
