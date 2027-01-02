# SHIFTS-BUG-080

## What happened

Saving a printer gave no clear confirmation, and the same printer was saved several times with no way to remove the extras.

## Fix

Save shows `Saved`. Saving the same host and port updates the existing row. Each saved row has Edit and swipe to delete. On launch, rows with the same host and port collapse to one, keeping the newest name.

## Tests

`testSavingSameHostAndPortUpdatesAndLaunchCollapsesDuplicates`
