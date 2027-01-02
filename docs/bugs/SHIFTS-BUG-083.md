# SHIFTS-BUG-083

## What happened

Every diagnostics line carried the earlier timestamps stacked in front of it, and one line was glued to the next.

## Fix

Loading the log parses each stored line and does not write those lines again. A new entry is appended as one newline-terminated line through a file handle, under the log lock. On read, glued lines are split and a stacked line keeps only the innermost entry.

## Tests

`testDiagnosticsLogSurvivesRelaunchWithOneTimestampPerLine`
