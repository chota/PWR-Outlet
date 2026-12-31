import Foundation
import XCTest
@testable import OutletCore

final class OnDemandReportTests: XCTestCase {
    func testP3FixturePagesRenderExpectedText() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = try KeysFixturePages.p3Pages()
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T08:02:00-06:00")!
        let gatherer = ReportGatherer(session: session, goals: .confirmedDefaults, now: now)
        var percents: [Int] = []
        let outcome = await gatherer.gather(
            kind: .dailyMetrics,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { percents.append($0.percent) }
        )
        guard case .dailyMetrics(let report) = outcome else {
            return XCTFail("expected daily metrics, got \(outcome)")
        }
        let expected = try String(contentsOf: FixtureSupport.fixtureURL("p3-mco.expected.txt"), encoding: .utf8)
            .trimmingCharacters(in: .newlines)
        XCTAssertEqual(report.lines().joined(separator: "\n"), expected)
        XCTAssertEqual(percents.first, 0)
        XCTAssertEqual(percents.last, 100)
        XCTAssertEqual(Set(percents).count > 2, true)
        let rendered = try report.render(widthDots: 512)
        XCTAssertEqual(rendered.width, 512)
        XCTAssertTrue(rendered.pixels.allSatisfy { $0 == 0 || $0 == 1 })
        XCTAssertTrue(server.requests.contains(where: { $0.url.contains("sr_2801") || $0.body.contains("sr_2801") }))
    }

    func testP4FixturePagesMatchExpectedCells() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = try KeysFixturePages.p4Pages()
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-09T10:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, goals: .confirmedDefaults, now: now)
        var steps: [String] = []
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { steps.append($0.step) }
        )
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        let expected = try loadP4Expected()
        let cells = expected["cells"] as! [String: Any]
        assertCells(report.lastWeek, cells["last_week"] as! [String: [String]])
        assertCells(report.thisWeek, cells["this_week"] as! [String: [String]])
        XCTAssertEqual(report.footerLines, (expected["text"] as! [String: Any])["footer"] as! [String])
        let rendered = try P4ClubTimeRenderer.render(report, widthDots: 576)
        XCTAssertEqual(rendered.width, 576)
        XCTAssertEqual(rendered.height, 1358)
        XCTAssertTrue(rendered.pixels.allSatisfy { $0 == 0 || $0 == 1 })
        XCTAssertTrue(steps.contains(where: { $0.contains("of") }))
    }

    func testMBRGoalsDefaultsEditFooterAndEquality() throws {
        let defaults = MBRGoalsTable.confirmedDefaults
        XCTAssertEqual(defaults.days[0].sales, 1800)
        XCTAssertEqual(defaults.days[4].loadMinutes, 7)
        XCTAssertEqual(defaults.days[5].extremesPct, 10)
        XCTAssertEqual(defaults.foodVariancePct, 0.4)
        XCTAssertEqual(defaults.splh, 60.39)
        XCTAssertEqual(defaults.weekSales, 23000)
        XCTAssertEqual(defaults.footerLine, "Goals as of 12/30/2026")

        var edited = defaults
        edited.days[0].sales = 1900
        edited.markEdited(on: ReportCalendar.parseISODate("2027-01-02")!)
        XCTAssertEqual(edited.footerLine, "Goals as of 1/2/2027")

        let monday = ReportCalendar.parseISODate("2027-01-04")!
        let summary = KeysSummaryRow(
            store: "9001",
            royaltySales: "1800",
            foodVariance: "0.4",
            eadt: "20.0",
            extPct: "0",
            avgLoad: "3.0"
        )
        let load = LoadAndGoFooters(store: "9001", actualInsiders: "20.0", actualDrivers: "10.0")
        let report = MBRGoalsDayReport.build(
            store: "9001",
            date: monday,
            summary: summary,
            loadAndGo: load,
            goals: defaults
        )
        XCTAssertEqual(report.title, "MBR Goals")
        XCTAssertEqual(report.rows.first(where: { $0.kind == .sales })?.missed, false)
        XCTAssertEqual(report.rows.first(where: { $0.kind == .foodVar })?.missed, false)
        XCTAssertEqual(report.rows.first(where: { $0.kind == .splh })?.actualText, "$60.00")
        XCTAssertTrue(report.footerLines.contains("Goals as of 12/30/2026"))

        let zeroHours = MBRGoalsDayReport.build(
            store: "9001",
            date: monday,
            summary: summary,
            loadAndGo: LoadAndGoFooters(store: "9001", actualInsiders: "0", actualDrivers: "0"),
            goals: defaults
        )
        XCTAssertEqual(zeroHours.rows.first(where: { $0.kind == .splh })?.actualText, "?")

        var missing = defaults
        missing.days[0].sales = nil
        let missingReport = MBRGoalsDayReport.build(
            store: "9001",
            date: monday,
            summary: summary,
            loadAndGo: load,
            goals: missing
        )
        XCTAssertEqual(missingReport.rows.first(where: { $0.kind == .sales })?.goalText, "–")
        XCTAssertNil(missingReport.rows.first(where: { $0.kind == .sales })?.missed)
        XCTAssertTrue(missingReport.footerLines.contains("No goal set"))

        let rendered = try MBRGoalsRenderer.render(report, widthDots: 512)
        XCTAssertEqual(rendered.width, 512)
        XCTAssertTrue(rendered.pixels.allSatisfy { $0 == 0 || $0 == 1 })
        XCTAssertTrue(rendered.text.contains("MBR Goals"))
        XCTAssertFalse(rendered.text.contains("1800"))
    }

    func testMBRGatherReadsSummaryAndLoadAndGo() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            KeysFixturePages.keysSummary(
                store: "2801",
                royalty: "1800",
                food: "0.4",
                eadt: "20.0",
                ext: "0",
                load: "3.0"
            )
        }
        server.loadAndGoHTML = { _ in
            KeysFixturePages.loadAndGo(store: "2801", insiders: "20.0", drivers: "10.0")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-05T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, goals: .confirmedDefaults, now: now)
        var percents: [Int] = []
        let outcome = await gatherer.gather(
            kind: .mbrGoals,
            store: "2801",
            mbrDate: ReportCalendar.parseISODate("2027-01-04"),
            cancel: ReportCancelFlag(),
            progress: { percents.append($0.percent) }
        )
        guard case .mbrGoals(let report) = outcome else {
            return XCTFail("expected MBR Goals, got \(outcome)")
        }
        XCTAssertEqual(report.rows.first(where: { $0.kind == .sales })?.actualText, "$1,800")
        XCTAssertEqual(report.rows.first(where: { $0.kind == .splh })?.actualText, "$60.00")
        XCTAssertEqual(percents.first, 0)
        XCTAssertEqual(percents.last, 100)
        XCTAssertTrue(server.requests.contains(where: { $0.url.contains("RPT=710") }))
        XCTAssertTrue(server.requests.contains(where: { $0.url.contains("RPT=4") }))
    }

    func testTodayIsRefusedForMBRGoals() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .mbrGoals,
            store: "2801",
            mbrDate: ReportCalendar.startOfDay(now),
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        XCTAssertEqual(outcome, .failed("Pick a past day. Today and future dates are not available."))
    }

    func testMissingDayPrintsQuestionMark() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let decoded = request.replacingOccurrences(of: "%2F", with: "/")
            if decoded.contains("12/28/2026") {
                return KeysFixturePages.keysSummary(store: "2801", wait: "")
            }
            return KeysFixturePages.keysSummary(store: "2801")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-09T10:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time")
        }
        XCTAssertEqual(report.lastWeek[0].cells[2], .unreadable)
        XCTAssertTrue(report.footerLines.contains("? = day in, value unreadable."))
    }

    func testStoreMismatchRetriesOnceThenFailsReport() async throws {
        let server = try FakePWRServer()
        server.keysStoreOnly = "2727"
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .dailyMetrics,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        XCTAssertEqual(outcome, .failed("PWR shows store 2727, expected 2801"))
        let posts = server.requests.filter { $0.method == "POST" && $0.url.contains("RPT=4") }.count
        XCTAssertEqual(posts, 2)
    }

    func testGatherAcrossSignOutSendsNothingMoreAndDoesNotSignIn() async throws {
        let server = try FakePWRServer()
        server.keysDelayMilliseconds = 250
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let gatherTask = Task {
            await gatherer.gather(
                kind: .dailyMetrics,
                store: "2801",
                cancel: ReportCancelFlag(),
                progress: { _ in }
            )
        }
        let started = Date().addingTimeInterval(2)
        while Date() < started {
            if server.requests.contains(where: { $0.url.contains("RPT=4") }) { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(server.requests.contains(where: { $0.url.contains("RPT=4") }))
        let before = server.requests.count
        await session.signOut()
        let outcome = await gatherTask.value
        XCTAssertEqual(outcome, .failed("PWR is signed out."))
        let after = Array(server.requests.dropFirst(before))
        let signInPosts = after.filter { $0.method == "POST" && $0.path == "/PWR/Login.aspx" }
        let furtherReads = after.filter {
            $0.url.contains("RPT=4") || $0.url.contains("RPT=710") || $0.path.hasSuffix("/GetReportJSON")
        }
        XCTAssertEqual(signInPosts.count, 0)
        XCTAssertEqual(furtherReads.count, 0)
        let signedOut = await session.userSignedOut
        XCTAssertTrue(signedOut)
        let stillSignedIn = await session.reportSignedIn()
        XCTAssertFalse(stillSignedIn)
    }

    func testCancelStopsAfterCurrentAction() async throws {
        let server = try FakePWRServer()
        server.keysDelayMilliseconds = 80
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-09T10:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let cancel = ReportCancelFlag()
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: cancel,
            progress: { progress in
                if progress.completed >= 2 {
                    cancel.cancel()
                }
            }
        )
        XCTAssertEqual(outcome, .cancelled)
        let posts = server.requests.filter { $0.method == "POST" && $0.url.contains("RPT=4") }.count
        XCTAssertLessThan(posts, 12)
    }

    func testReportRequestsUseTokenHeadersAndTokenNeverLeaks() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let queue = PWRActionQueue(clock: ImmediateReportClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: log)
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)

        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, goals: .confirmedDefaults, now: now)
        let daily = await gatherer.gather(kind: .dailyMetrics, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        let club = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        let mbr = await gatherer.gather(
            kind: .mbrGoals,
            store: "2801",
            mbrDate: ReportCalendar.parseISODate("2027-01-05"),
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        guard case .dailyMetrics(let dailyReport) = daily else { return XCTFail("daily metrics failed: \(daily)") }
        guard case .clubTime(let clubReport) = club else { return XCTFail("club time failed: \(club)") }
        guard case .mbrGoals(let mbrReport) = mbr else { return XCTFail("mbr failed: \(mbr)") }

        let reportRequests = server.requests.filter {
            $0.url.contains("RPT=4") || $0.url.contains("RPT=710") || $0.path.hasSuffix("/GetReportJSON")
        }
        XCTAssertFalse(reportRequests.isEmpty)
        for request in reportRequests {
            XCTAssertEqual(request.headers["accept"], PWRAntiForgery.accept, request.url)
            XCTAssertEqual(request.headers["x-requested-with"], "XMLHttpRequest", request.url)
            XCTAssertEqual(request.headers["requestverificationtoken"], "csrf-fixture-token", request.url)
        }
        XCTAssertTrue(reportRequests.contains(where: { $0.url.contains("RPT=710") && $0.method == "POST" }))
        XCTAssertTrue(reportRequests.contains(where: { $0.method == "POST" && $0.body.contains("__CALLBACKPARAM") }))

        let dailyReceipt = try dailyReport.render(widthDots: 512)
        let clubReceipt = try P4ClubTimeRenderer.render(clubReport, widthDots: 512)
        let mbrReceipt = try MBRGoalsRenderer.render(mbrReport, widthDots: 512)
        let reportText = [
            dailyReport.lines().joined(separator: "\n"),
            clubReport.footerLines.joined(separator: "\n"),
            mbrReport.footerLines.joined(separator: "\n"),
        ].joined(separator: "\n")
        let requestLog = await session.logLines.joined(separator: "\n")
        let diagnostics = log.contents()
        let bundle = ProblemReport(title: "Report token check", note: diagnostics, commit: "unknown")
        let zip = ReportBundle.zip(report: bundle, logText: diagnostics, screenshot: nil, extras: [])
        let bundleText = ZipStore.list(zip).map { String(decoding: $0.data, as: UTF8.self) }.joined(separator: "\n")
        let previewNote = "preview \(dailyReceipt.width)x\(dailyReceipt.height) \(clubReceipt.width) \(mbrReceipt.width)"
        for text in [reportText, requestLog, diagnostics, bundleText, previewNote] {
            XCTAssertFalse(text.contains("csrf-fixture-token"))
            XCTAssertFalse(text.contains("RequestVerificationToken"))
        }
        XCTAssertFalse(String(decoding: dailyReceipt.packedRows, as: UTF8.self).contains("csrf-fixture-token"))
        XCTAssertFalse(String(decoding: clubReceipt.packedRows, as: UTF8.self).contains("csrf-fixture-token"))
        XCTAssertFalse(String(decoding: mbrReceipt.packedRows, as: UTF8.self).contains("csrf-fixture-token"))
    }

    func testKeysSummaryIgnoresGetReportJSON500AndStillReadsTheGrid() async throws {
        let server = try FakePWRServer()
        server.keysReportJSONStatus500 = true
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let queue = PWRActionQueue(clock: ImmediateReportClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: log)
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertFalse(report.lastWeek[0].cells.contains(.unreadable))
        let keysJSON = server.requests.filter { $0.path.hasSuffix("/GetReportJSON") && ($0.url.contains("rptID=4") || $0.url.contains("rptID=710")) }
        XCTAssertEqual(keysJSON.count, 0)
        let diagnostics = log.contents()
        XCTAssertTrue(diagnostics.contains("Keys Summary"))
        XCTAssertTrue(diagnostics.contains("reply bytes"))
        XCTAssertTrue(diagnostics.contains("store yes"))
        XCTAssertFalse(diagnostics.contains("csrf-fixture-token"))
        XCTAssertFalse(diagnostics.contains("$1,000"))
    }

    func testGridWithNoStoreRowShowsErrorInsteadOfDashes() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            """
            <table id="ASPxGridViewMainReport">
            <tr><td class="dxgvHeader">Store</td><td class="dxgvHeader">Club Time</td></tr>
            </table>
            """
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        guard case .failed(let reason) = outcome else {
            return XCTFail("expected error, got \(outcome)")
        }
        XCTAssertEqual(reason, "Mon 12/28: PWR returned no store row")
    }

    func testPartialClubTimeMarksFailedDays() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let decoded = request.replacingOccurrences(of: "%2F", with: "/")
            if decoded.contains("12/28/2026") || decoded.contains("customDateBegin=12/28/2026") {
                return "<table><tr><td class=\"dxgvHeader\">Store</td></tr></table>"
            }
            return KeysFixturePages.keysSummary(store: "2801")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(
            kind: .clubTime,
            store: "2801",
            cancel: ReportCancelFlag(),
            progress: { _ in }
        )
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertEqual(report.failedDays, ["Mon 12/28: PWR returned no store row"])
        XCTAssertTrue(report.footerLines.contains("Mon 12/28: PWR returned no store row"))
    }

    func testMobileKeysPage500ShowsPlainError() async throws {
        let server = try FakePWRServer()
        server.keysPageStatus500 = true
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: PWR error 500 on page"))
    }

    func testGridPost500ShowsPlainError() async throws {
        let server = try FakePWRServer()
        server.keysGridStatus500 = true
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: PWR error 500 on grid"))
    }

    func testEmptyDayStoreRowFailsWithNoData() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            KeysFixturePages.keysSummary(store: "2801", singles: "", ext: "", load: "", wait: "", club: "")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: no data for this day"))
    }

    func testPartialWeekShowsAReasonPerFailedDay() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let decoded = request.replacingOccurrences(of: "%2F", with: "/")
            if decoded.contains("12/28/2026") {
                return KeysFixturePages.keysSummary(store: "2801", singles: "-", ext: "-", load: "-", wait: "-", club: "-")
            }
            if decoded.contains("12/29/2026") {
                return "<table><tr><td class=\"dxgvHeader\">Store</td></tr></table>"
            }
            return KeysFixturePages.keysSummary(store: "2801")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertEqual(report.failedDays, [
            "Mon 12/28: no data for this day",
            "Tue 12/29: PWR returned no store row",
        ])
        XCTAssertTrue(report.footerLines.contains("Mon 12/28: no data for this day"))
        XCTAssertTrue(report.footerLines.contains("Tue 12/29: PWR returned no store row"))
    }

    func testWrongDayGridIsRejected() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            KeysFixturePages.keysSummary(store: "2801", range: "12/01/2026")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: PWR returned a different day"))
    }

    func testClubTimeFooterLinesDoNotOverlap() throws {
        var report = P4ClubTimeReport.build(store: "2801", latest: ReportCalendar.parseISODate("2027-01-05")!, days: [:])
        report.failedDays = [
            "Mon 12/28: PWR error 500 on grid",
            "Tue 12/29: no data for this day",
            "Wed 12/30: PWR returned a different day",
        ]
        let rendered = try P4ClubTimeRenderer.render(report, widthDots: 576)
        let footer = report.footerLines.compactMap { line in rendered.layout.first(where: { $0.source == line }) }
        XCTAssertEqual(footer.count, report.footerLines.count)
        for index in 1..<footer.count {
            XCTAssertLessThan(footer[index - 1].inkMaxY, footer[index].inkMinY, "\(footer[index - 1].source) overlaps \(footer[index].source)")
        }
        XCTAssertLessThanOrEqual(footer.last!.inkMaxY, rendered.height)
    }

    func testPartialDailyMetricsShowsTheSectionReason() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            if request.contains("BusWTD") {
                return KeysFixturePages.keysSummary(store: "2801", singles: "", ext: "", load: "", wait: "", club: "")
            }
            return KeysFixturePages.keysSummary(store: "2801")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .dailyMetrics, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .dailyMetrics(let report) = outcome else {
            return XCTFail("expected daily metrics, got \(outcome)")
        }
        let text = report.lines().joined(separator: "\n")
        XCTAssertTrue(text.contains("❗ no data for this day"))
        XCTAssertFalse(text.contains("couldn't read"))
    }

    func testKeysPostBodyIsFormEncodedAndDiagnosticsStayPrivate() async throws {
        let server = try FakePWRServer()
        defer { server.stop() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let log = DiagnosticsLog(directory: folder)
        let queue = PWRActionQueue(clock: ImmediateReportClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue, diagnostics: log)
        let signedIn = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(signedIn, .ok)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .clubTime = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        let posts = server.requests.filter { $0.method == "POST" && $0.url.contains("RPT=4") }
        XCTAssertFalse(posts.isEmpty)
        XCTAssertTrue(posts.allSatisfy { !$0.url.contains("scopeCode") && !$0.url.contains("dateOptionName") })
        let gets = server.requests.filter { $0.method == "GET" && $0.url.contains("RPT=4") }
        XCTAssertTrue(gets.allSatisfy { $0.url == "/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2" })
        XCTAssertTrue(posts.contains(where: { ($0.body.removingPercentEncoding ?? $0.body).contains("BusLatest") }))
        XCTAssertTrue(posts.contains(where: { ($0.body.removingPercentEncoding ?? $0.body).contains("BusCustom|12/28/2026:12/28/2026") }))
        XCTAssertFalse(posts.contains(where: { $0.body.contains("date-selection") || $0.body.contains("scopeCode") || $0.body.contains("customDateBegin") }))
        if let body = posts.first?.body {
            let names = body.split(separator: "&").map { part -> String in
                let raw = part.split(separator: "=", maxSplits: 1).first.map(String.init) ?? ""
                return raw.removingPercentEncoding ?? raw
            }
            XCTAssertEqual(names, KeysGridCallback.fieldOrder)
        }
        XCTAssertEqual(posts.first?.headers["content-type"], "application/x-www-form-urlencoded; charset=UTF-8")
        let diagnostics = log.contents()
        XCTAssertTrue(diagnostics.contains("requested 12/28/2026"))
        XCTAssertTrue(diagnostics.contains("option BusCustom"))
        XCTAssertTrue(diagnostics.contains("args 9|9|sr_9999|9999|"))
        XCTAssertTrue(diagnostics.contains("fields "))
        XCTAssertTrue(diagnostics.contains("CALLBACK proven-from-JS"))
        XCTAssertTrue(diagnostics.contains("JS-state unproven"))
        XCTAssertTrue(diagnostics.contains("PTD-begin unproven"))
        XCTAssertTrue(diagnostics.contains("POST-headers different"))
        XCTAssertTrue(diagnostics.contains("date-source report-date-range"))
        XCTAssertTrue(diagnostics.contains("row-kind data"))
        XCTAssertTrue(diagnostics.contains("rows "))
        XCTAssertFalse(diagnostics.contains("csrf-fixture-token"))
        XCTAssertFalse(diagnostics.contains("$1,000"))
        XCTAssertFalse(diagnostics.contains("fixture-pass"))
        XCTAssertFalse(diagnostics.contains("shell-view"))
    }

    func testKeysCallbackMatchesCustomRecipeForDecember28() {
        let day = ReportCalendar.parseISODate("2026-12-28")!
        let args = KeysGridCallback.args(report: 4, store: "2801", option: "BusCustom", begin: day, end: day)
        XCTAssertEqual(args, "4|1|sr_2801|2801|BusCustom|12/28/2026:12/28/2026||||")
        XCTAssertEqual(args.utf16.count, 52)
        let callback = KeysGridCallback.callbackParam(args: args)
        XCTAssertEqual(
            callback,
            "c0:KV|2;[];FR|2;-1;CT|2;{};CR|2;{};GB|72;14|CUSTOMCALLBACK52|4|1|sr_2801|2801|BusCustom|12/28/2026:12/28/2026||||;"
        )
    }

    func testKeysCallbackMatchesLatestRecipe() {
        let day = ReportCalendar.parseISODate("2027-01-05")!
        let args = KeysGridCallback.args(report: 4, store: "2801", option: "BusLatest", begin: day, end: day)
        XCTAssertEqual(args, "4|1|sr_2801|2801|BusLatest|1/5/2027:1/5/2027||||")
        XCTAssertEqual(args.utf16.count, 48)
        let callback = KeysGridCallback.callbackParam(args: args)
        XCTAssertEqual(
            callback,
            "c0:KV|2;[];FR|2;-1;CT|2;{};CR|2;{};GB|68;14|CUSTOMCALLBACK48|4|1|sr_2801|2801|BusLatest|1/5/2027:1/5/2027||||;"
        )
    }

    func testGridWithNoDateTextIsUnverified() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            "<div data-unverified-day=\"1\"></div>" + KeysFixturePages.keysSummary(store: "2801", club: "99.0")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: PWR didn't say which day this is."))
    }

    func testPrintedDateDoesNotOverrideTheGridRange() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let range = KeysFixturePages.callbackRange(from: request) ?? "1/5/2027"
            return "<div>Printed 12/01/2026</div>" + KeysFixturePages.keysSummary(store: "2801", range: range)
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertTrue(report.failedDays.isEmpty)
        XCTAssertFalse(report.thisWeek.contains(where: { $0.cells.contains(.unreadable) && ReportCalendar.isoDate($0.date) <= "2027-01-05" }))
    }

    func testStoreCellShapesMatchThePickedStore() {
        let shapes = [
            "2801",
            "#2801",
            "2801 - Sample Town",
            "<a href=\"#\">2801</a>",
            "2801\u{00A0}Sample",
        ]
        for shape in shapes {
            let html = storeGrid(storeCell: shape)
            let row = KeysReportParse.summaryRow(from: html, expectedStore: "2801")
            XCTAssertEqual(row?.clubTime, "10.5", shape)
            XCTAssertEqual(row?.extPct, "20.0", shape)
        }
        let scoped = storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_2801")
        XCTAssertEqual(KeysReportParse.summaryRow(from: scoped, expectedStore: "2801")?.clubTime, "10.5")
    }

    func testScopeTokenAndStorePrefixRejectLongerStoreNumbers() {
        XCTAssertNil(KeysReportParse.summaryRow(from: storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_28010"), expectedStore: "2801"))
        XCTAssertNil(KeysReportParse.summaryRow(from: storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_12801"), expectedStore: "2801"))
        XCTAssertEqual(
            KeysReportParse.summaryRow(from: storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_2801|2801"), expectedStore: "2801")?.clubTime,
            "10.5"
        )
        XCTAssertNil(KeysReportParse.summaryRow(from: storeGrid(storeCell: "28010 - Sample"), expectedStore: "2801"))
        XCTAssertEqual(
            KeysReportParse.summaryRow(from: storeGrid(storeCell: "2801 - Sample"), expectedStore: "2801")?.clubTime,
            "10.5"
        )
        XCTAssertFalse(KeysReportParse.gridInspect(storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_28010"), expectedStore: "2801").storeMatched)
        XCTAssertNotEqual(KeysReportParse.shownStore(from: storeGrid(storeCell: "Sample", rowHTMLExtra: "sr_28010")), "2801")
    }

    func testFooterStoreRowDoesNotMatch() {
        let html = """
        <div id="report-date-range">12/28/2026</div>
        <table id="ASPxGridViewMainReport">
        <tr><td class="dxgvHeader">Store</td><td class="dxgvHeader">Club Time</td></tr>
        <tr class="dxgvFooter"><td class="dxgv">Current stores 2801</td><td class="dxgv">99.0</td></tr>
        <tr class="dxgvDataRow"><td class="dxgv">Same stores</td><td class="dxgv">88.0</td></tr>
        </table>
        """
        XCTAssertNil(KeysReportParse.summaryRow(from: html, expectedStore: "2801"))
        let inspect = KeysReportParse.gridInspect(html, expectedStore: "2801")
        XCTAssertFalse(inspect.storeMatched)
        XCTAssertEqual(inspect.matchedRowKind, "footer")
    }

    func testMetricColumnsFollowHeaderTextWhenShuffled() {
        let html = """
        <div id="report-date-range">12/28/2026</div>
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Club Time</td>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">% of Orders in Singles</td>
          <td class="dxgvHeader">Avg Wait Time</td>
          <td class="dxgvHeader">% of Est Extreme Deliveries</td>
          <td class="dxgvHeader">Avg Order Load Time</td>
        </tr>
        <tr class="dxgvDataRow">
          <td class="dxgv">11.5</td>
          <td class="dxgv">#2801</td>
          <td class="dxgv">62.0</td>
          <td class="dxgv">3.0</td>
          <td class="dxgv">20.0</td>
          <td class="dxgv">7.5</td>
        </tr>
        </table>
        """
        let row = KeysReportParse.summaryRow(from: html, expectedStore: "2801")
        XCTAssertEqual(row?.clubTime, "11.5")
        XCTAssertEqual(row?.singlesPct, "62.0")
        XCTAssertEqual(row?.avgWait, "3.0")
        XCTAssertEqual(row?.extPct, "20.0")
        XCTAssertEqual(row?.avgLoad, "7.5")
        let inspect = KeysReportParse.gridInspect(html, expectedStore: "2801")
        XCTAssertEqual(inspect.headerHits, "Ext 4 Load 5 Wait 3 Club 0 Sing 2")
        XCTAssertEqual(inspect.storeCellShape, "#9999")
        XCTAssertEqual(inspect.matchedRowKind, "data")
    }

    func testStoreOpenedDateWithoutReportRangeIsUnverified() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { _ in
            "<div data-unverified-day=\"1\">Store opened 12/28/2026</div>"
                + KeysFixturePages.keysSummary(store: "2801", club: "99.0")
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        XCTAssertEqual(outcome, .failed("Mon 12/28: PWR didn't say which day this is."))
        if case .clubTime(let report) = outcome {
            XCTFail("numbers were printed: \(report.thisWeek)")
        }
    }

    func testCallbackEnvelopeParsesEscapedGridWithLeadingCell() {
        for storeCell in ["2801 - Sample Town", "<a href=\"#\">2801</a>"] {
            let html = liveShapeGrid(storeCell: storeCell, includeClub: true)
            let envelope = callbackEnvelope(html)
            let row = KeysReportParse.summaryRow(from: envelope, expectedStore: "2801")
            XCTAssertEqual(row?.extPct, "20.0", storeCell)
            XCTAssertEqual(row?.avgLoad, "7.5", storeCell)
            XCTAssertEqual(row?.avgWait, "3.0", storeCell)
            XCTAssertEqual(row?.clubTime, "10.5", storeCell)
            XCTAssertEqual(row?.singlesPct, "62.0", storeCell)
        }
    }

    func testMissingMetricHeaderLeavesThatMetricUnread() {
        let html = liveShapeGrid(storeCell: "2801", includeClub: false)
        let row = KeysReportParse.summaryRow(from: html, expectedStore: "2801")
        XCTAssertEqual(row?.extPct, "20.0")
        XCTAssertNil(row?.clubTime)
        let report = P4ClubTimeReport.build(
            store: "2801",
            latest: ReportCalendar.parseISODate("2026-12-28")!,
            days: ["2026-12-28": row]
        )
        XCTAssertEqual(report.lastWeek[0].cells[3], .unreadable)
    }

    func testLatestDayWithNoStoreRowIsNotInYet() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let decoded = request.removingPercentEncoding ?? request
            if decoded.contains("BusLatest") {
                return "<script>cpDPZ_PWR_GRID_LASTPARAMS='BusLatest|1/5/2027:1/5/2027'</script><table id=\"ASPxGridViewMainReport\"><tr class=\"dxgvDataRow\"><td class=\"dxgv\">No data</td></tr></table>"
            }
            let range = KeysFixturePages.callbackRange(from: request) ?? "12/28/2026"
            return KeysFixturePages.keysSummary(store: "2801", range: range)
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-06T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertTrue(report.failedDays.isEmpty)
        XCTAssertEqual(report.thisWeek[1].cells, Array(repeating: .notInYet, count: 5))
        XCTAssertEqual(ReportCalendar.isoDate(report.latest), "2027-01-05")
    }

    func testMondayLatestWithNoDataKeepsThisWeekAndDashesMonday() async throws {
        let server = try FakePWRServer()
        server.keysSummaryHTML = { request in
            let decoded = request.removingPercentEncoding ?? request
            if decoded.contains("BusLatest") {
                return "<script>cpDPZ_PWR_GRID_LASTPARAMS='BusLatest|1/4/2027:1/4/2027'</script><table id=\"ASPxGridViewMainReport\"><tr class=\"dxgvDataRow\"><td class=\"dxgv\">No data</td></tr></table>"
            }
            let range = KeysFixturePages.callbackRange(from: request) ?? "12/28/2026"
            return KeysFixturePages.keysSummary(store: "2801", range: range)
        }
        defer { server.stop() }
        let session = await signedIn(server)
        let now = ISO8601DateFormatter().date(from: "2027-01-05T09:00:00-06:00")!
        let gatherer = ReportGatherer(session: session, now: now)
        let outcome = await gatherer.gather(kind: .clubTime, store: "2801", cancel: ReportCancelFlag(), progress: { _ in })
        guard case .clubTime(let report) = outcome else {
            return XCTFail("expected club time, got \(outcome)")
        }
        XCTAssertEqual(ReportCalendar.isoDate(report.latest), "2027-01-04")
        XCTAssertEqual(ReportCalendar.isoDate(report.thisWeek[0].date), "2027-01-04")
        XCTAssertEqual(report.thisWeek[0].cells, Array(repeating: .notInYet, count: 5))
        XCTAssertEqual(ReportCalendar.isoDate(report.lastWeek[0].date), "2026-12-28")
        XCTAssertFalse(report.lastWeek[6].cells.contains(.notInYet))
    }

    func testStructureDiagnosticsUseAlignedStoreCell() {
        let html = liveShapeGrid(storeCell: "2801 - Sample Town", includeClub: true)
        let line = KeysReportParse.structureDiagnostics(html)
        XCTAssertTrue(line.contains("leading-cells 1"), line)
        XCTAssertTrue(line.contains("store-shape 9999 - Aaaaaa Aaaa"), line)
        XCTAssertFalse(line.contains("store-shape  "), line)
    }

    func testPrintPathEncodesPreviewBitmap() throws {
        let report = P4ClubTimeReport.build(store: "2801", latest: ReportCalendar.parseISODate("2027-01-08")!, days: [:])
        let receipt = try P4ClubTimeRenderer.render(report, widthDots: 512)
        let printer = SavedPrinter(
            label: "2801 - Cut Table",
            storeNumber: "2801",
            location: "Cut Table",
            driver: .escpos,
            host: "127.0.0.1",
            port: 9100,
            widthDots: 512
        )
        let prepared = ReportPrintPath.prepare(receipt: receipt, printer: printer)
        XCTAssertEqual(prepared.receipt.pixels, receipt.pixels)
        XCTAssertFalse(prepared.encoded.isEmpty)
        XCTAssertEqual(prepared.encoded, ESCPOSEncoder.encode(receipt: receipt, cut: true, bandHeight: printer.bandHeight))
    }

    private func liveShapeGrid(storeCell: String, includeClub: Bool) -> String {
        let clubHeader = includeClub
            ? "<td class=\"dxgvHeader\"><span>Club<br>&nbsp;Time</span></td>"
            : ""
        let clubCell = includeClub ? "<td class=\"dxgv\">10.5</td>" : ""
        return """
        <script>cpDPZ_PWR_GRID_LASTPARAMS='BusCustom|12/28/2026:12/28/2026'</script>
        <table>
        <tr>
          <td class="dxgvHeader"><span>Store</span></td>
          <td class="dxgvHeader"><span>% of Est<br>&nbsp;Extreme Deliveries</span></td>
          <td class="dxgvHeader"><span>Avg Order Load Time</span></td>
          <td class="dxgvHeader"><span>Avg Wait Time</span></td>
          \(clubHeader)
          <td class="dxgvHeader"><span>% of Orders in Singles</span></td>
        </tr>
        </table>
        <table id="ASPxGridViewMainReport">
        <tr class="dxgvDataRow">
          <td class="dxgv"></td>
          <td class="dxgv">\(storeCell)</td>
          <td class="dxgv">20.0</td>
          <td class="dxgv">7.5</td>
          <td class="dxgv">3.0</td>
          \(clubCell)
          <td class="dxgv">62.0</td>
        </tr>
        </table>
        """
    }

    private func callbackEnvelope(_ html: String) -> String {
        let escaped = html
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "/", with: "\\/")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "/*DX*/({'id':0,'result':'\(escaped)'})"
    }

    private func storeGrid(storeCell: String, rowHTMLExtra: String = "") -> String {
        """
        <div id="report-date-range">12/28/2026</div>
        <table id="ASPxGridViewMainReport">
        <tr>
          <td class="dxgvHeader">Store</td>
          <td class="dxgvHeader">% of Est Extreme Deliveries</td>
          <td class="dxgvHeader">Avg Order Load Time</td>
          <td class="dxgvHeader">Avg Wait Time</td>
          <td class="dxgvHeader">Club Time</td>
          <td class="dxgvHeader">% of Orders in Singles</td>
        </tr>
        <tr class="dxgvDataRow" data-scope="\(rowHTMLExtra)">
          <td class="dxgv">\(storeCell)</td>
          <td class="dxgv">20.0</td>
          <td class="dxgv">7.5</td>
          <td class="dxgv">3.0</td>
          <td class="dxgv">10.5</td>
          <td class="dxgv">62.0</td>
        </tr>
        </table>
        """
    }

    private func signedIn(_ server: FakePWRServer) async -> PWRNativeSession {
        let queue = PWRActionQueue(clock: ImmediateReportClock())
        await queue.setWait(.off)
        let session = PWRNativeSession(baseURL: server.baseURL, queue: queue)
        let status = await session.signIn(PWRLogin(username: "fixture-user", password: "fixture-pass"))
        XCTAssertEqual(status, .ok)
        return session
    }

    private func loadP4Expected() throws -> [String: Any] {
        let data = try Data(contentsOf: FixtureSupport.fixtureURL("p4-club-time.expected.json"))
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    private func assertCells(_ rows: [P4DayRow], _ expected: [String: [String]]) {
        for row in rows {
            let labels = row.cells.map(P4ClubTimeRenderer.cellLabel)
            XCTAssertEqual(labels, expected[row.label], row.label)
        }
    }
}

private struct ImmediateReportClock: PWRClock {
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async {
        await Task.yield()
    }
}
