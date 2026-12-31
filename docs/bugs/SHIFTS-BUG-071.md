# SHIFTS-BUG-071

## Part B: reporter share

After Save report, the reporter had no share action. Sharing lived only under Tools > Reports, and the reporter stayed open with no confirmation.

Save report now builds the same zip bundle, opens the share sheet immediately, and shows `Saved. Also in Tools > Reports.` The reporter closes when the share sheet closes. If saving or the bundle write fails, the sheet shows the plain reason.

Tools > Reports lists newest first with the created time. Each row still has Share report, which returns the bundle URL.

The shared bundle redacts credentials, cookie values, and page text from `report.md` and `log.txt`.
