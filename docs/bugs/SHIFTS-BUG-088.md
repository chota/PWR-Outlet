# SHIFTS-BUG-088

## What happened

The stats receipt said some figures couldn't be read: future orders, clocked in, labor, variance cost, hours, rush DE, and `CCCs: couldn't check`.

## Fix

Future orders uses `Today's Future Timed Order Ct` from the Real Time Sales grid that Read Sales already loads. The other figures stay unread because the staged sources do not document an exact live request and response shape for them.

## Sources

| Figure | Source | Status |
|---|---|---|
| future orders | Sales grid column `Today's Future Timed Order Ct`, already read by the proven Sales request | proven as a count |
| clocked in | `pwr-shift-callouts/SKILL.md` names Real Time Labor. No exact live request or response shape. | missing |
| labor | same skill, Real Time Labor `Total Labor %`. SCR-13 Daily Labor Variance was not run live. | missing |
| variance cost | same skill, Real Time Labor `Variance Cost %`. No exact live request. | missing |
| hours | same skill, current and ideal hours. No exact live request. | missing |
| rush DE | `pwr-shift-callouts/SKILL.md` says where PWR shows this is unknown. | missing |
| CCCs | skill names Cust Care Case List Detail. No endpoint or response shape. | missing |

## Tests

`testSalesFutureCountPrintsAndOtherUnreadFiguresStayListed`
