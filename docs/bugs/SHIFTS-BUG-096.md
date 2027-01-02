# SHIFTS-BUG-096

## What happened

On macOS, `FieldToolkitTests.testPortCheckAgainstLocalFakeServers` stuck in `HungListener.fill()` for over 3 minutes during a full `swift test` run. Run alone, the test passed. `fill()` used a blocking `connect()`. The test called `fill()` only when the TEST-NET probe did not time out, and under full-suite load that probe did not time out. After the listen queue filled, the next blocking connect waited forever because the listener never accepts.

## Fix

`fill()` uses non-blocking connects and a hard deadline, and stops when cancelled. The listener and client sockets close in teardown. The test always probes the hung listener with a short timeout, so the timeout classification does not depend on the TEST-NET probe. The test fails if the whole check exceeds 5 seconds.

The app port check already uses a non-blocking connect and `poll` with the probe timeout, so it did not have this unbounded connect.

## Tests

`testPortCheckAgainstLocalFakeServers`
