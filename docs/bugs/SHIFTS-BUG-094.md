# SHIFTS-BUG-094

## What happened

A missing `Variance Cost` header made the dollar lookup take the `Variance Cost %` cell.

## Fix

Header lookup is exact after trimming whitespace, `&nbsp;`, and `<br>`. There is no contains fallback. A missing or blank `Variance Cost` cell leaves the dollar figure unread, and the receipt says `variance cost dollars` couldn't be read.

## Tests

`testVarianceCostLookupIsExactAndBlankDollarIsUnread`
