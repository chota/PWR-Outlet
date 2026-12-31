# SHIFTS-BUG-073

## What happened

On phone build `8b6d0483`, the Club Time Report for the picked store printed a dash in every cell. The diagnostics log showed sign-in OK and the store list 200, then repeated cycles of `GET GetReportJSON?rptID=4...` returning 500, `GET MobileKeys.aspx?RPT=4&RGID=2&...` 200, and `POST MobileKeys.aspx?RPT=4&RGID=2` 200. About nine cycles ran over 30 seconds. The report finished with dashes and no error.

## Root cause

Keys Summary is `RPT=4&RGID=2`. `GetReportJSON` with `rptID=4` and no `dashID` is not a known JSON report, so a 500 there is expected. The Keys read still treated that call as a required pre-check.

When the grid POST returned 200 but no row matched the picked store, the gatherer stored a missing day. Club Time then drew unreadable or empty cells and still showed a finished report.

## Fix

Keys reads no longer call `GetReportJSON`. A non-200 page or grid reply fails that day with a short reason such as `PWR error 500 on page` or `PWR error 500 on grid`.

If no Club Time day returns a parsed store row, the report stops with a plain error such as `Mon 12/28: PWR error 500 on grid`. If some days parse and others fail, each failed day is its own footer line with the day and the reason. A store row whose metric cells are all empty or dashes fails that day with `no data for this day`. After each grid read, a shown date range or as-of date that does not match the requested day fails with `PWR returned a different day`, so one day's data is not repeated across the report.

The Club Time footer grows with the number of lines, so failed-day lines do not overlap `Latest PWR day:`.

Daily metrics that lose one section print that section's reason instead of a bare `couldn't read`.

The Keys POST body is `application/x-www-form-urlencoded`, with names and values percent-encoded.

Each day writes privacy-safe diagnostics: the requested date, the selected `#date-selection` label, the date-range label PWR shows (dates only), the posted field names only, and the row, header, and store-match counts. Cell values, names, page text, tokens, and cookies are not logged.

## Date mechanics

The Keys capture says yesterday is `Latest Date`. A single past day is `Custom` with begin equal to end.

## Request details: proven and unproven

Proven by batch2 C4:

- Keys Summary is `RPT=4&RGID=2`.
- `#date-selection` visible labels include `Latest Date`, `Week to Date`, `Period Weeks to Date`, and `Custom`.
- A single past day is chosen with Custom, and `#custom_date_begin_selector` and `#custom_date_end_selector` are set to the same day.
- Filter `#row_type_selection` options are PCYA, PCWA, Order PCYA, and Order PCWA. The capture records the options, not which one is the default.

Proven by the 11:55 PM phone log:

- `GET GetReportJSON?rptID=4` returned 500.
- `GET MobileKeys.aspx?RPT=4&RGID=2` returned 200.
- `POST MobileKeys.aspx?RPT=4&RGID=2` returned 200, and the Club Time report still printed dashes.

Unproven. The next phone log will prove or disprove each of these:

- `date-selection` posted values (the visible labels, versus some other posted value).
- Custom-day field names actually accepted by the POST (`custom_date_begin_selector`, `custom_date_end_selector`, `customDateBegin`, `customDateEnd`).
- `scopeCode` as `sr_<store>` on the Keys grid POST.
- The row-type default posted with the grid.
- `__CALLBACKPARAM` value `c0:`.

The earlier `dateOptionName` field is still sent. It is also unproven.

## Tests

Synthetic fixtures cover a 500 on the old `GetReportJSON` pre-check, a MobileKeys page 500, a grid POST 500, an empty store row, a partial week with a reason per day, a grid for the wrong day, footer lines that do not overlap, form-encoded POST bodies, and the existing happy-path fixture pages.
