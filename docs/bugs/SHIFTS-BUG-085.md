# SHIFTS-BUG-085

## What happened

Once the diagnostics log reached 2 MB, each new write left the file over the cap and wrote the new line twice.

## Fix

`write()` adds the entry first. If the saved size would pass 2 MB, the log drops whole lines from the front and rewrites the file. It does not append that line again after the trim. Under the cap, the new line is appended once with a trailing newline.

## Tests

`testDiagnosticsLogStaysUnderTheCapWithoutDuplicateLines`
