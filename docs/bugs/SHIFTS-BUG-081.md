# SHIFTS-BUG-081

## What happened

Tapping Test print opened the location picker because the controls in that row shared one tap target.

## Fix

Edit and Test print use `buttonStyle(.borderless)` so each control has its own target.

## Tests

`PrinterTestPrintUITests.testTestPrintDoesNotOpenTheLocationPicker`
