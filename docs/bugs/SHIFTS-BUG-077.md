# SHIFTS-BUG-077

## What happened

On phone build `f0536166` at 1:00 AM CT, nothing loaded again. The request was fine. Every day returned callback 200, about 66 KB, `rows 1`, `headers 23`, `store yes`, a range matching the requested day, and `date-source LASTPARAMS`. `store-shape` was empty and `headers-found` was `Ext missing Load missing Wait missing Club missing Sing missing` on every day. The 12/30 `BusLatest` reply returned `rows 1`, `store no`, `row-kind none`.

## Root cause

The counters used substring matches, so they saw the markup. The grid parser extracted no header text and no cells from the live callback reply. That reply is a callback `text/plain` envelope, not plain HTML. The grid HTML sits inside the envelope with escaped quotes and slashes. Headers can sit in a separate header table, with nested spans, `<br>`, and NBSP.

## Fix

Before parsing, the reply is unwrapped: a `/*DX*/` prefix and wrapping parentheses are removed, the `result` or `html` string is extracted, and JS string escapes are decoded. Plain HTML is parsed as is.

Header cells are collected from `td` or `th` elements whose class contains `dxgvHeader`, or from the header row of the main grid table. Header text is normalized: tags stripped, `<br>` turned into a space, whitespace and NBSP collapsed, then matched case-insensitively. The five Keys Summary metrics match by contains: `% of Est Extreme Deliveries`, `Avg Order Load Time`, `Avg Wait Time`, `Club Time`, `% of Orders in Singles`.

Data rows are `tr` elements whose class contains `dxgvDataRow`. If a data row has more cells than there are headers, leading indicator or hidden cells are dropped until the counts match. The Store cell is then the first remaining data cell. Header index N maps to that aligned cell. The shared store matcher is used, and `shownStore` uses the same normalization.

A Latest Date reply, or any day after the last day that has data, whose reply has no store data row and only an empty or `no data` row, shows as not in yet (dash). An earlier day with no store row still uses the plain error.

When headers or the store cell are missing, diagnostics log the envelope prefix shape (first 24 characters, letters to a/A, digits to 9), whether unwrap and decode happened, the header-cell count, normalized header text only when it exactly matches one of the 23 Keys Summary column names (otherwise the shape), the data-row cell count, and the store-cell shape. Values, names, page text, tokens, and cookies are not logged.

The Keys request is unchanged.

## Tests

- `testCallbackEnvelopeParsesEscapedGridWithLeadingCell` unwraps a `/*DX*/` envelope with escaped HTML, a separate header table with nested spans, `<br>` and NBSP, a leading indicator cell, and Store cells `2801 - Sample Town` and a link-wrapped `2801`. All five metrics parse to the fixture values.
- `testMissingMetricHeaderLeavesThatMetricUnread` leaves Club Time unreadable when that header is missing, which prints `?`.
- `testLatestDayWithNoStoreRowIsNotInYet` treats a Latest Date reply with only a `No data` row as not in yet.
