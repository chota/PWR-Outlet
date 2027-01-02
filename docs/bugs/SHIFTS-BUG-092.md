# SHIFTS-BUG-092

## What happened

A Load and Go footer with a leading `1` put the Store text in Actual Insiders and the insiders value in Actual Del Expert.

## Fix

Footer rows use the same leading-cell alignment as data rows. Column lookup is by header name.

## Tests

`testLoadAndGoFooterWithLeadingOneMapsInsidersAndDrivers`
