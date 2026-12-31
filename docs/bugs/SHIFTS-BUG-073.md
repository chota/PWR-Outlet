# SHIFTS-BUG-073

## What happened

On phone build `8b6d0483`, the Club Time Report for the picked store printed a dash in every cell. The diagnostics log showed sign-in OK and the store list 200, then repeated cycles of `GET GetReportJSON?rptID=4...` returning 500, `GET MobileKeys.aspx?RPT=4&RGID=2&...` 200, and `POST MobileKeys.aspx?RPT=4&RGID=2` 200. About nine cycles ran over 30 seconds. The report finished with dashes and no error.

## Root cause

Keys Summary is `RPT=4&RGID=2`. `GetReportJSON` with `rptID=4` and no `dashID` is not a known JSON report, so a 500 there is expected. The Keys read still treated that call as a required pre-check.

When the grid POST returned 200 but no row matched the picked store, the gatherer stored a missing day. Club Time then drew unreadable or empty cells and still showed a finished report.

## Fix

Keys reads no longer call `GetReportJSON`. A non-200 page or grid reply fails that day with the step and status.

If no Club Time day returns a parsed store row, the report stops with a plain error such as `PWR returned an error for Keys Summary, day Latest Date, status 500` or `PWR returned no store row for Keys Summary, day ...`. If some days parse and others fail, the receipt footer lists `Failed days:`.

Each day writes privacy-safe diagnostics: page status, grid status, reply byte count, whether the reply looks like a DevExpress callback, `tr.dxgvDataRow` count, header count, whether a row matched `sr_<store>` or the store number, and which `#date-selection` label the page shows as selected. Cell values, names, page text, tokens, and cookies are not logged.

## Date mechanics

The Keys capture says yesterday is `Latest Date`. A single past day is `Custom` with begin equal to end. The read now sends `#date-selection` labels from that capture, plus `custom_date_begin_selector` and `custom_date_end_selector` for Custom. The earlier `dateOptionName` and `customDateBegin` / `customDateEnd` fields are still sent.

Uncertainty: the capture records element ids and visible option labels, not the posted form names. The box Playwright scripts are not proof of the native request shape. The DevExpress callback parameter stays `c0:`, matching the Sales grid callback already used by the app. If a later capture shows a different callback payload or field name, that is the next change.

## Tests

Synthetic fixtures cover a 500 on the old `GetReportJSON` pre-check, a grid with no store row that must show an error instead of dashes, a partial Club Time read that marks failed days, and the existing happy-path fixture pages.
