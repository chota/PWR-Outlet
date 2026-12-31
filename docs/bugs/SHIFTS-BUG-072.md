# SHIFTS-BUG-072

## What happened

On the phone, shaking the app crashed with `-[UIWindowScene outletMotionEnded:with:]: unrecognized selector`.

A later Mac run found a second failure: shaking while the Tape detail sheet was open did not crash, but the reporter never appeared.

## Root cause

The shake hook swapped `motionEnded` by looking it up on `UIWindow`. `UIWindow` does not implement `motionEnded` itself, so the lookup found `UIResponder.motionEnded`. The swap then changed motion handling for every responder, including `UIWindowScene`. A shake asked the scene to run a method that only existed on the swapped window helper, and the app crashed.

After that crash was fixed, the reporter still lived on a root SwiftUI `.sheet(isPresented: $model.showReporter)`. SwiftUI presents one sheet at a time on that view. If Tape, a share sheet, or another sheet was already up, the root sheet could not open, so a shake inside that sheet did nothing.

## Fix

The app now creates its own `ShakeDetectingWindow` through a scene delegate. That window overrides `motionEnded`, posts the shake, and calls `super`. No method swap, no class swap, and no change to `UIResponder` or `UIWindowScene`.

On a shake, `ReporterPresenter` walks to the topmost presented view controller and presents the reporter there. That covers Tape, the Tape PNG share sheet, Tools report share, and any other sheet already on screen. If the reporter is already showing, the shake is ignored. Closing the reporter, or finishing its share sheet, dismisses that presented host. Attach to report waits until the Tape sheet has closed, then opens the reporter on the screen underneath.

A debug launch argument `-simulate-shake` shows a Simulate shake control that sends the same window `motionEnded` path the phone uses.

## Tests

`ShakeReporterUITests` simulates a shake on Store, on Settings opened through More, inside the reporter sheet, inside the Tape detail sheet, inside the Tape PNG share sheet, and on Store with the keyboard up. Each case checks that the reporter is open and the app stays in the foreground. The Tape cases launch with `-uitest-reset-tape`, which clears leftover Simulator tape rows and seeds one synthetic entry. Each tape row uses `tape-entry-<id>`, and the test taps that seeded row.

`ShakeDetectionTests` checks that `UIWindowScene` and a plain `UIResponder` do not respond to any `outlet` selector, and that the app window still handles `motionEnded`. It also checks that the presenter walks from the root to a presented sheet.
