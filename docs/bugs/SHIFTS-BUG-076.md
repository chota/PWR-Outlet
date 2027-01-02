# SHIFTS-BUG-076

## What happened

On phone build `5d54daad` at 12:46 AM CT, the Keys Summary request was proven. All 10 days returned callback 200, about 66 KB, 1 row, 23 headers, diagnostics `store yes`, and a range equal to the requested day. The report still loaded nothing: `Mon 12/21: PWR returned no store row.`

## Root cause

Diagnostics matched a store when any cell contained the store number or `sr_<store>`. `summaryRow` required the Store cell to equal exactly `2801`. The live Store cell carries more than the bare number, so the row was counted as a match and then rejected.

## Fix

`summaryRow`, `shownStore`, and diagnostics share one matcher. The Store cell is stripped of tags, NBSP, and extra whitespace. A data row matches when the Store cell starts with the store number as a whole token, such as `^#?2801\b`, or when the row HTML contains `sr_2801`. Footer rows labeled Current stores or Same stores never match.

Metric columns are picked by header text: Ext `% of Est Extreme Deliveries`, Load `Avg Order Load Time`, Wait `Avg Wait Time`, Club `Club Time`, Sing `% of Orders in Singles`. A missing header leaves that metric unreadable, which prints `?`.

Diagnostics add the Store cell shape (digits to 9, letters to a/A), which of the five headers were found and their indices, and whether the matched row is a data row or a footer. Cell values are not logged.

The Keys request is unchanged.

## Tests

- `testStoreCellShapesMatchThePickedStore` covers `2801`, `#2801`, `2801 - Sample Town`, a link-wrapped `2801`, NBSP, and `sr_2801`.
- `testFooterStoreRowDoesNotMatch` rejects Current stores and Same stores footer rows.
- `testMetricColumnsFollowHeaderTextWhenShuffled` picks metrics by header after the columns are reordered.
