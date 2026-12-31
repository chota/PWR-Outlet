# SHIFTS-BUG-072

## What happened

On the phone, shaking the app crashed with `-[UIWindowScene outletMotionEnded:with:]: unrecognized selector`.

## Root cause

The shake hook swapped `motionEnded` by looking it up on `UIWindow`. `UIWindow` does not implement `motionEnded` itself, so the lookup found `UIResponder.motionEnded`. The swap then changed motion handling for every responder, including `UIWindowScene`. A shake asked the scene to run a method that only existed on the swapped window helper, and the app crashed.

## Fix

The app now creates its own `ShakeDetectingWindow` through a scene delegate. That window overrides `motionEnded`, opens the reporter on a shake, and calls `super`. No method swap, no class swap, and no change to `UIResponder` or `UIWindowScene`. A shake while the reporter is already open leaves the reporter open.

A debug launch argument `-simulate-shake` shows a Simulate shake control that sends the same window `motionEnded` path the phone uses.

## Tests

`ShakeReporterUITests` simulates a shake on Store, on Settings opened through More, inside the reporter sheet, and on Store with the keyboard up. Each case checks that the reporter is open and the app stays in the foreground.

`ShakeDetectionTests` checks that `UIWindowScene` and a plain `UIResponder` do not respond to any `outlet` selector, and that the app window still handles `motionEnded`.
