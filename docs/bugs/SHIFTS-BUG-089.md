# SHIFTS-BUG-089

## What happened

Club Time showed `PWR shows store 1, expected 2801`. The Keys replies unwrapped with 22 headers. The latest-day log recorded `store-shape 9`.

## Shape

The log masks the store cell. The latest-day shape is one digit, `9`. Custom-day replies recorded 23 data cells, 1 leading cell, and an empty store shape. The fixture uses a leading cell `1` and a masked Store cell `2801 - Aaaaaa Aaaa`. The log did not record the latest-day data-cell count, so diagnostics now include that count on the next read.

## Fix

A leading indicator cell is dropped when the next cell is a store cell. `shownStore` reads the aligned Store cell with the 078 matcher.

## Tests

`testLeadingIndicatorCellDoesNotBecomeStoreOne`
