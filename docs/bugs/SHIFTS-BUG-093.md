# SHIFTS-BUG-093

## What happened

An empty future-orders cell was dropped, so the receipt printed the next column as the future-order count. A Sales row with a leading `1` shifted the later columns.

## Fix

The shared grid parser keeps empty cells in place. Sales rows use the same leading-cell alignment as Keys rows. An empty future-orders cell stays unread.

## Tests

- `testEmptyFutureOrdersCellDoesNotTakeTheNextColumn`
- `testSalesLeadingOneKeepsRoyaltyAndFutureOrders`
