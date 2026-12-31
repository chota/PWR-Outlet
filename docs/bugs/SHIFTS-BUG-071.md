# SHIFTS-BUG-071

## Part B: reporter share

After Save report, the reporter had no share action. Sharing lived only under Tools > Reports, and the reporter stayed open with no confirmation.

Save report now builds the same zip bundle, opens the share sheet immediately, and shows `Saved. Also in Tools > Reports.` The reporter closes when the share sheet closes. If saving or the bundle write fails, the sheet shows the plain reason.

Tools > Reports lists newest first with the created time. Each row still has Share report, which returns the bundle URL.

The shared bundle redacts credentials, cookie values, and page text from `report.md` and `log.txt`.

## Part C: build stamp

`BuildStamp` no longer hardcodes a commit. An Xcode Run Script before Compile Sources writes the short git SHA, plus `-dirty` when the tree has changes, to `DERIVED_FILE_DIR/OutletCommit.txt`. A second script after Resources copies that value into the built Info.plist key `OutletCommit` and into the app bundle. If git is unavailable, the stamp is `unknown`. The generated stamp file is not committed.

Problem reports, the diagnostics ready line, and the Tools build label read `BuildStamp.commit` at runtime.
