# SHIFTS-BUG-071

## What happened

On the first live form sign-in, the username and password were entered and Sign in was tapped. Nothing visible changed. The phone diagnostics file had only the app-ready line, because sign-in wrote no diagnostics.

## Root cause

Settings had a Sign in button and no status line, so a tap from Settings showed neither progress nor the result. The button stayed enabled, with no spinner, and a second tap could start another sign-in. Any thrown error, including no network, a timeout, or a blocked request, was turned into the same sign-in failure, so the real reason was lost. The landed page was also treated as a sign-in page whenever the text `txtUsername` appeared, which does not match the reference classifier. That classifier treats one password field as the sign-in page, and treats a final URL still on Login.aspx as a failed sign-in.

## Fix

Store and Settings both show `Signing in to PWR...` immediately, then `Signed in` or a plain reason. Sign in is disabled and a progress view is shown while the attempt runs. A second tap is ignored. Each explicit tap makes one attempt. A failed credential sign-in stays latched until the login is edited or Try again is tapped. Network and timeout failures show their own reason and do not latch.

The sign-in POST sends every hidden field from Login.aspx, plus the username, password, and sign-in button names from that page. After the POST, success means the final URL is past Login.aspx and the page class is ok. Sign-in steps go to the diagnostics log under `pwr`: start, method and path, status code, page kind, and outcome. The log does not include credentials, cookies, query values, or page text.

## Tests

`ShiftBug071Tests` covers a realistic Login.aspx fixture and the redirect chain, a wrong password with no second POST, a timeout, an offline host, Settings and Store status text, one sign-in for a double tap, and diagnostics redaction.

## Part B: reporter share

After Save report, the reporter had no share action. Sharing lived only under Tools > Reports, and the reporter stayed open with no confirmation.

Save report now builds the same zip bundle, opens the share sheet immediately, and shows `Saved. Also in Tools > Reports.` The reporter closes when the share sheet closes. If saving or the bundle write fails, the sheet shows the plain reason.

Tools > Reports lists newest first with the created time. Each row still has Share report, which returns the bundle URL.

The shared bundle redacts credentials, cookie values, and page text from `report.md` and `log.txt`.

## Part C: build stamp

`BuildStamp` no longer hardcodes a commit. An Xcode Run Script before Compile Sources writes the short git SHA, plus `-dirty` when the tree has changes, to `DERIVED_FILE_DIR/OutletCommit.txt`. A second script after Resources copies that file into the app bundle. The built Info.plist is left to Xcode. If git is unavailable, the stamp is `unknown`. The generated stamp file is not committed.

Problem reports, the diagnostics ready line, and the Tools build label read `BuildStamp.commit` at runtime.

## Part D: tap swallowed by keyboard-dismiss gesture

On the phone, Sign in still did nothing. The diagnostics log showed the app launch and no `Sign in tapped` line, so the button action never ran.

The Form on Store, Settings, and Printers had a tap gesture on the whole form to dismiss the keyboard. On iOS 17 and 18 that gesture can take the tap that should have pressed a button in the form. If a field was focused, the first tap only closed the keyboard.

The form-wide tap gesture is removed. Keyboard dismissal stays on scroll and on the Done toolbar. Sign in clears focus and starts sign-in in the same tap, and the diagnostics log records `Sign in tapped` before any field check. `SignInTapUITests` taps Sign in once on Store and on Settings while the username field is focused, first with empty fields and then with a dummy login pointed at no server. On iPhone the seven-tab layout puts Settings under More, so the test opens the Settings tab when it is on the tab bar, otherwise it opens More and then the Settings row.

## Part D: shake hook and Form taps

On the phone, Sign in taps did nothing. The shake hook swapped SwiftUI's window class with `object_setClass`, which can break window event handling on device.

Shake detection now exchanges `UIWindow.motionEnded` once, posts `.deviceDidShake`, and calls the original implementation. The window keeps its own class. No view becomes first responder. The hook view does not take hits.

`StoreSignInTapUITests.testStoreSignInFiresAfterShakeHookIsInstalled` taps Store Sign in with empty fields and expects `Enter the PWR username and password.` after one tap.

Printers, Lab, Settings, and Store use `scrollDismissesKeyboard(.interactively)` and the Done toolbar. They do not put a tap gesture on a container that holds Buttons.

## Part E: store list 403, missing XHR headers and anti-forgery token

After sign-in landed on MobileKeys.aspx, the store-list request returned 403 and the app said the store list could not be read.

The store-list request did not send the headers PWR's own page sends: Accept, Content-Type, X-Requested-With, and RequestVerificationToken. The token comes from the landed page and stays in memory only.

The store list, LogoutUser, and the grid callback now send those headers and the token. The store-list query stays `scopeCode=%22sr_selectmany%22`. If the token is missing after sign-in, the app loads the landed MobileKeys page once, then asks for the store list once. A 403 shows `PWR refused the store list request (403).` and the diagnostics log records the status code only. The token is not logged.

PWR kit page fetches, DevExpress callbacks, Keys POSTs, and LogoutUser use the same header and token path. The token stays out of the diagnostics log, report bundles, debug snapshots, and the PWR kit request log.

## Part F: the app's own firewall blocked the sign-in POST

On the phone, Sign in showed `The request was blocked by the app's read-only rule.` The app refused its own sign-in POST.

The real Login.aspx form action is relative and can include a query or HTML entities. The app turned that into a path the old POST allowlist did not recognize.

Read-only POST allowlist removed by owner decision, 2026-12-30 9:41 PM CT.

The form action is decoded, resolved against the Login.aspx page, and kept only when it stays on the PWR host under `/PWR/`. Otherwise the app posts to `/PWR/Login.aspx`. Requests stay on the PWR host under `/PWR/` so the session is not sent to another host. Diagnostics lines are flushed to disk as they are written.

PWR kit requests use the same host and `/PWR/` scope.
