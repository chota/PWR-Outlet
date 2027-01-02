# SHIFTS-BUG-074

## What happened

On head `7ec64f3b`, the Club Time wrong-day check did not hold in two cases.

A grid with Club Time `99.0` and no date text was accepted and shown as that day's data. A grid whose range was the requested latest day, preceded by `Printed 12/01/2026`, was rejected as a different day.

## Root cause

The day check scanned the whole page for the first date-like text. If the page showed no date, the check was skipped and the numbers were printed. If an older Printed date appeared before the report range, that Printed date was treated as the report day.

## Fix

The day check reads only the date range that belongs to the grid or the callback reply: `cpDPZ_PWR_GRID_LASTPARAMS` when present, `#report-date-range`, or a range beside `#ASPxGridViewMainReport`. A `Printed` line is ignored.

If that reply has no report range, the day is unverified. The read fails with `PWR didn't say which day this is.` and the report does not print numbers for that day.

If the report range does not match the requested day, the day fails with `PWR returned a different day`.

## Tests

- `testGridWithNoDateTextIsUnverified` returns a store row with no report date and expects `Mon 12/28: PWR didn't say which day this is.`
- `testPrintedDateDoesNotOverrideTheGridRange` puts `Printed 12/01/2026` before the grid's own range and expects the matching day to be accepted.
