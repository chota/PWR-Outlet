# SHIFTS-BUG-088

## What happened

The stats receipt said some figures couldn't be read: future orders, clocked in, labor, variance cost, hours, rush DE, and `CCCs: couldn't check`.

## Fix

Future orders uses the Sales grid count. Clocked in, labor, variance cost, and hours come from the captured Real Time Labor callback. Rush DE and CCCs stay unread.

The Labor read opens `GET /PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2` and POSTs the same path. The callback argument is `926|1|sr_<store>|<store>|RealTime|<start>:<end>||||`. The captured `__CALLBACKPARAM` uses `KV|8;["<store>"]`. The current Sales read still posts to `RPT=747&RGID=1&RsgID=1` with `KV|2;[]`. The Labor request follows the capture, not the Sales URL.

The store row uses the 078 matcher. `cpDPZ_PWR_GRID_LASTPARAMS` must name report 926 and the store scope. A login-page landing uses the SHIFTS-BUG-090 re-login rule.

## Figure status

| Figure | Source | Status |
|---|---|---|
| future orders | Sales grid `Today's Future Timed Order Ct` | wired |
| clocked in | Labor 926 `# DE` + `# Inside` | wired |
| labor | Labor 926 `Total Labor %` | wired |
| variance cost | Labor 926 `Variance Cost` and `Variance Cost %` | wired |
| hours | Labor 926 `Current Labor Hours` / `Current Ideal Hours` | wired |
| rush DE | report 268 captured only with the All filter, and GetReportJSON has returned 500 live | unread |
| CCCs | no capture | couldn't check |

## Tests

- `testLaborFixtureReadsHeaderNamesAndNegativePercents`
- `testLaborMissingHeaderLeavesThatFigureUnread`
- `testLaborReadUsesCapturedCallbackAndFixture`
- `testSalesFutureCountPrintsAndOtherUnreadFiguresStayListed`
