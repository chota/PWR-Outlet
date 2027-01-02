# SHIFTS-BUG-087

## What happened

Printed receipts, Tape entries, and previews ended with `Store 2801 local practice, not company standard.`

## Fix

That footer line is removed. No replacement line is added.

## Tests

`testReceiptsOmitTheLocalPracticeFooter`
