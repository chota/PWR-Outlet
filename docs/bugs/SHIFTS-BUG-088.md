# SHIFTS-BUG-088

## What happened

The stats receipt said some figures couldn't be read: future orders, clocked in, labor, variance cost, hours, rush DE, and `CCCs: couldn't check`.

## Fix

Future orders uses the Sales grid count. Clocked in, labor, variance cost, and hours come from Real Time Labor report 926. CCCs use Case List Detail report 122 on `RPT=4&RGID=2`, scope `sr_<store>|<store>|ShowMostRecent`, filter `All:CustCareTree`. The response is accepted only with the DevExpress envelope and matching `cpDPZ_PWR_GRID_LASTPARAMS`. An empty grid prints `CCCs: none open`. Rows print `CCCs: N open` and diagnostics log `ccc-rows unproven`. Row contents are not printed. Anything else prints `CCCs: couldn't check`. A login landing uses the SHIFTS-BUG-090 path.

Drivers needed uses the November GetReportJSON request for report 268 with the All filter. The receipt sums `Data[].ORDER_RACK`. A total of 2 or more prints `Drivers needed: 2+ deliveries on the rack`. A total under 2 prints nothing. A failed request, login landing, or missing `ORDER_RACK` lists `drivers needed` as unread. Report 675 and the Sales `# on the Rack` column are not used.

The initial CCC callback uses `KV|2;[]` because the capture did not record whether that initial key list is accepted.

## Figure status

| Figure | Source | Status |
|---|---|---|
| future orders | Sales grid `Today's Future Timed Order Ct` | wired |
| clocked in | Labor 926 `# DE` + `# Inside` | wired |
| labor | Labor 926 `Total Labor %` | wired |
| variance cost | Labor 926 `Variance Cost` and `Variance Cost %` | wired |
| hours | Labor 926 `Current Labor Hours` / `Current Ideal Hours` | wired |
| drivers needed | report 268 `ORDER_RACK` sum, All filter | wired |
| CCCs | report 122, ShowMostRecent, All:CustCareTree | wired; populated rows unproven |

## Tests

- `testEmptyCCCGridPrintsNoneOpen`
- `testTwoCCCRowsPrintTwoOpenWithoutRowContents`
- `testWrongCCCParamsOrMissingEnvelopeCannotBeChecked`
- `testRackTotalFourPrintsDriversNeeded`
- `testRackTotalOnePrintsNothing`
- `testRackFailureListsDriversNeeded`
- `testUserVisibleStringsDoNotSayRushDE`
- `testLaborAndSalesCallbackDatesArePadded`
