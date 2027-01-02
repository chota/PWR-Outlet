# SHIFTS-BUG-078

## What happened

On head `f0536166`, a Keys Summary row marked `sr_28010` was accepted as store 2801 and showed Club Time 10.5.

## Root cause

The `sr_<store>` check was a substring match. `sr_28010` contains `sr_2801`, so the longer store number counted as a match.

## Fix

`sr_<store>` matches only as a whole token: the character before it is the start of the text or a non-alphanumeric character, and the character after it is a non-digit or the end of the text. `rowMatchesStore`, `shownStore`, and diagnostics use that rule.

The Store cell leading-token rule likewise rejects a longer number. `28010 - Sample` and `12801` do not match store 2801. `2801 - Sample` does.

The Keys request and the callback unwrap from SHIFTS-BUG-077 are unchanged.

TODO: the live store-cell shape fixture will be added from the next phone log. The 12:46 AM log predates the store-shape field, and at 1:00 AM the parser failed before reading the cell.

## Tests

`testScopeTokenAndStorePrefixRejectLongerStoreNumbers` rejects `sr_28010`, `sr_12801`, and Store cell `28010 - Sample`, and accepts `sr_2801|2801` and `2801 - Sample`.
