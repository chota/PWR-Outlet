# SHIFTS-BUG-073

## What happened

On phone build `8b6d0483`, the Club Time Report for the picked store printed a dash in every cell. The diagnostics log showed sign-in OK and the store list 200, then repeated cycles of `GET GetReportJSON?rptID=4...` returning 500, `GET MobileKeys.aspx?RPT=4&RGID=2&...` 200, and `POST MobileKeys.aspx?RPT=4&RGID=2` 200. The report finished with dashes and no error.

A later phone log from `7ec64f3b` showed, for every day including Latest Date, `rows 0`, `headers 0`, and no store row. The Keys POST shape was wrong.

## Root cause

Keys Summary is `RPT=4&RGID=2`. `GetReportJSON` with `rptID=4` and no `dashID` is not a known JSON report, so a 500 there is expected.

The grid is returned by a callback POST. The earlier read posted `scopeCode`, `date-selection`, `dateOptionName`, custom date fields, and `__CALLBACKPARAM=c0:`. The captured grid POST does not use those fields. The date option and dates travel inside `__CALLBACKPARAM`.

## Fix

Keys reads no longer call `GetReportJSON`.

The read GETs `/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2` with no extra query. It keeps `__VIEWSTATE`, `__VIEWSTATEGENERATOR`, `__EVENTTARGET`, `__EVENTARGUMENT`, and `download_token_value_id` from the server HTML. It reads `#PwrDefaultScopeCode`, `#PwrDefaultScopeDesc`, `#PwrDefaultBeginDate`, `#PwrDefaultEndDate`, and `#PwrDefaultDateOption` into memory only.

The callback argument is `4|1|sr_<store>|<store>|<option>|<M/D/YYYY>:<M/D/YYYY>||||`, with no leading zeros. A single past day uses `BusCustom` with begin equal to end. Latest Date uses `BusLatest` and the default begin and end dates when `#PwrDefaultDateOption` is the latest option; otherwise it uses yesterday.

The POST uses the captured field order and `Content-Type: application/x-www-form-urlencoded; charset=UTF-8`. It does not send `scopeCode`, `date-selection`, `dateOptionName`, or custom date fields. State fields that JavaScript builds, and that the server HTML does not contain, are sent empty.

A non-200 page or grid reply fails that day with a short reason. An empty store row fails with `no data for this day`. A grid that does not say which day it is fails with `PWR didn't say which day this is.` A grid whose own range does not match the requested day fails with `PWR returned a different day`.

Each request writes a privacy-safe diagnostics line: requested date, option name, args shape with digits replaced by 9, field names, reply bytes, row, header, and store-match counts, the date range shown (dates only), and whether each request detail is proven or unproven. Cell values, names, page text, tokens, cookies, and default-div values are not logged.

## Request details

Labels match the Dec 31 capture file.

Proven-by-capture:

- `GET` and `POST` `/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2`. Query keys are only `RPT` and `RGID`.
- The first GET has no `tr.dxgvDataRow`. The grid rows arrive in the POST reply, `text/plain`.
- POST `Content-Type` is `application/x-www-form-urlencoded; charset=UTF-8`.
- POST field names, in order: `__EVENTTARGET`, `__EVENTARGUMENT`, `__VIEWSTATE`, `__VIEWSTATEGENERATOR`, `ASPxGridViewMainReport`, `ASPxGridViewMainReport$DXContextMenu_Columns`, `ASPxGridViewMainReport$DXContextMenu_Rows`, `ASPxGridViewMainReport$DXContextMenu_GroupFooter`, `ASPxPopupControl1State`, `download_token_value_id`, `LegalMsgPopupState`, `DXScript`, `DXCss`, `__CALLBACKID`, `__CALLBACKPARAM`.
- `__EVENTTARGET` and `__EVENTARGUMENT` were empty on the captured initial callback. `download_token_value_id` was present and empty.
- The captured POST does not include `scopeCode`, `date-selection`, `dateOptionName`, or the custom date fields.
- `__CALLBACKID` shape matches `ASPxGridViewMainReport`. Earlier saved callbacks sent that value.
- `__CALLBACKPARAM` is the long callback string, not bare `c0:`.
- Hidden defaults `#PwrDefaultScopeCode`, `#PwrDefaultBeginDate`, `#PwrDefaultEndDate`, and `#PwrDefaultDateOption` are present. `#PwrDefaultScopeDesc` is in earlier saved server HTML.

Proven-by-capture (earlier):

- Latest Date = `BusLatest`. Custom = `BusCustom`. Period Weeks to Date = `BusPTD`.
- Store scope `sr_2801` with description `2801` was used on this endpoint for other reports.
- A single day on the same endpoint used `BusCustom` with begin equal to end.

From-JS:

- The inner argument is `rptID|isNewReport|scopeCode|displayText|dateOptionName|begin:end|summaryGroup|rowType|columnFilterName|columnFilterValue`.
- Dates are `M/D/YYYY:M/D/YYYY` with no leading zeros.
- `__CALLBACKPARAM` is `c0:KV|2;[];FR|2;-1;CT|2;{};CR|2;{};GB|<len>;14|CUSTOMCALLBACK<len>|<args>;`. Lengths are UTF-16 counts, before encoding.
- A native client can send the Custom callback directly after the initial GET.
- `#date-selection` is a menu, not a posted select. Custom dates are date boxes, not posted selector fields.

Proven live 12/31 12:46 AM CT on `5d54daad`:

- A direct single-store `BusCustom` callback for 12/21 through 12/29 and a `BusLatest` callback for 12/30 each returned callback 200, about 66 KB, 1 row, and 23 headers.
- `isNewReport=1` after each fresh GET.

Not used:

- `isNewReport` on later same-page requests. Each day read starts with a fresh GET.

Different from the browser capture:

- POST headers. The app sends Accept `application/json, text/javascript, */*; q=0.01`, `X-Requested-With: XMLHttpRequest`, and `RequestVerificationToken`. The capture sent Accept `*/*` and no `X-Requested-With`.

Unproven:

- Week to Date option value `BusWTD`.
- Period-to-date begin date. The read currently sends the last Sunday as both begin and end.
- Empty JavaScript state fields: `ASPxGridViewMainReport`, the three `$DXContextMenu_*` fields, `ASPxPopupControl1State`, `LegalMsgPopupState`, `DXScript`, and `DXCss`.
- The row-type default. The callback sends that field empty.
- Where the live reply carries the date. The log line records `LASTPARAMS` or `report-date-range` when one of those matched.

## Tests

`testKeysCallbackMatchesCustomRecipeForDecember28` and `testKeysCallbackMatchesLatestRecipe` build the callback and compare it with the recipe, including lengths.

Synthetic fixtures also cover a page 500, a grid 500, an empty store row, a partial week, a wrong day, a missing day label, a Printed date beside the grid range, form field order, and the happy-path pages.
