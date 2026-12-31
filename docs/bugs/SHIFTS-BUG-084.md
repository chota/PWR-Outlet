# SHIFTS-BUG-084

## What happened

Problem-report screenshots were blank white.

## Fix

Before the reporter is presented, the app snapshots the topmost controller view, or the key window, with `drawHierarchy(afterScreenUpdates: false)`. The reporter uses that image.

## Tests

`testScreenshotCheckRejectsUniformWhite`
