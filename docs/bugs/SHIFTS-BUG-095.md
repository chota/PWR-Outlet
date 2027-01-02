# SHIFTS-BUG-095

## What happened

A short header row could drop a real cell and read the wrong store, including `1`.

## Fix

Rows align on the Store header and the data cell that passes the 078 store matcher. If the header row is too short to align safely, the row stays unread with `PWR grid headers could not be aligned`. A valid 2801 row with a leading `1` still reads.

## Tests

`testMissingHeaderWithLeadingOneDoesNotInventAStore`
