# SHIFTS-BUG-079

## What happened

Find printers listed the same office printer five times and no receipt printers.

## Fix

Discovery keeps one row per host, whatever service types that host advertises. Each host is probed. It counts as a receipt printer when TCP 9100 answers a DLE EOT status request, or when ePOS answers. Other devices show `not a receipt printer` and cannot be saved. Manual host and port entry stays available, with port default 9100. There is no subnet scan.

## Tests

`testFindPrintersDedupesByHostAndClassifiesReceiptReplies`
