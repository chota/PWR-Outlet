# SHIFTS-BUG-082

## What happened

Read Sales showed `missing`. The phone log recorded GetReportJSON returning 500, the same failure class as `rptID=4`.

## Fix

Sales no longer calls GetReportJSON. It GETs `/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1` and POSTs a grid callback, then parses the reply with the Keys decoder and the whole-token store matcher. A failed reply shows a plain reason such as `PWR error 500 on Sales`. A bare `missing` is not shown.

## Proven and unproven

Proven by the earlier capture summary:

- Real Time Sales grid data arrives by POST `/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1`.
- GET of that URL loads the page. The grid arrives in the POST reply.
- Captured Sales columns include Store, Today's Royalty Sales, Today's Ord Cnt, Today's Future Timed Order Ct, OTD Last 30, Load Last 30, eADT, and As Of (Eastern Time).

Proven by the Keys capture, and reused here:

- Callback POST field order and the `c0:` callback envelope.

Unproven:

- Sales callback argument `747|1|sr_<store>|<store>|RealTime|<date>:<date>||||`.
- That the Sales page accepts the Keys callback field set unchanged.

Diagnostics mark the Sales GET proven, the POST field order proven from the Keys capture, and the Sales callback argument and `RealTime` option unproven.

## Tests

`testSalesGridReadsWithoutGetReportJSONAndNamesA500`
