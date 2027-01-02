# SHIFTS-BUG-075

## What happened

On head `5d54daad`, a date that was not the report's own range could still verify a day. With no `cpDPZ_PWR_GRID_LASTPARAMS` and no `#report-date-range`, the text `Store opened 12/28/2026` before the grid verified Mon 12/28, and that day's Club Time `99.0` was shown.

## Root cause

The day check fell back to a date beside the grid when LASTPARAMS and `#report-date-range` were absent.

## Fix

The day check uses only `cpDPZ_PWR_GRID_LASTPARAMS` and `#report-date-range`. Every other date fallback is removed. If neither source is present, the day fails with `PWR didn't say which day this is.` and the report prints no numbers for that day.

The diagnostics line records which of those two sources matched, or `none`.

## Request labels

- Direct single-store `BusCustom` and `BusLatest` callbacks: proven live 12/31 12:46 AM CT.
- `isNewReport=1` after each fresh GET: proven live.
- `isNewReport` on later same-page requests: not used. Each day read starts with a fresh GET.
- Period-to-date begin date: unproven.
- Row-type default: unproven.
- POST headers differ from the browser capture: the app sends Accept `application/json, text/javascript, */*; q=0.01`, `X-Requested-With: XMLHttpRequest`, and `RequestVerificationToken`. The browser capture sent Accept `*/*` and no `X-Requested-With`.
- Where the live reply carries the date: the log line records `LASTPARAMS` or `report-date-range`.

## Tests

`testStoreOpenedDateWithoutReportRangeIsUnverified` uses a `Store opened 12/28/2026` fixture with neither date source and expects `Mon 12/28: PWR didn't say which day this is.` with no printed numbers.
