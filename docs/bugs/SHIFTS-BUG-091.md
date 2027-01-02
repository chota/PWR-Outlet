# SHIFTS-BUG-091

## What happened

The saved printer port showed as `9,100`.

## Fix

The port is rendered with `String(port)` and `Text(verbatim:)`.

## Tests

`testSavedPrinterPortTextHasNoGroupingSeparator`
