import CovaneCore
import Foundation
import Testing

@Suite struct TestRuntimeTests {
    private func timing(_ json: String) throws -> TestTiming {
        try TestTiming(json: Data(json.utf8))
    }

    private func results() throws -> TestResults {
        let xml = Data(
            #"<testsuite><testcase name="a" time="8000"/><testcase name="b" time="8000"/></testsuite>"#
                .utf8)
        return try TestResults(junitXML: xml, label: "unit")
    }

    @Test func cardsUseTheirOwnMeasuredIntervals() throws {
        let html = TestsPage(
            title: "Kit", results: try results(),
            timing: try timing(
                #"{"elapsedSeconds":5,"groups":[{"label":"unit","elapsedSeconds":2}]}"#)
        ).html
        #expect(html.contains(#"<p class="test-figure">2.00<span> s</span></p>"#))
        #expect(html.contains(#"<p class="test-figure">5.00<span> s</span></p>"#))
        #expect(!html.contains("4h 26m"))
    }

    @Test func compoundDurationsSeparateEveryHeadlineUnitFromItsFigure() throws {
        let html = TestsPage(
            title: "Kit", results: try results(),
            timing: try timing(
                #"{"elapsedSeconds":3675,"groups":[{"label":"unit","elapsedSeconds":75}]}"#)
        ).html
        #expect(html.contains(#"<p class="test-figure">1<span>h</span> 1<span>m</span></p>"#))
        #expect(html.contains(#"<p class="test-figure">1<span>m</span> 15<span>s</span></p>"#))
        #expect(html.contains(#"<span class="time">2h 13m</span>"#))
    }

    @Test func groupTimingDoesNotInventAWholeRunDuration() throws {
        let html = TestsPage(
            title: "Kit", results: try results(),
            timing: try timing(#"{"groups":[{"label":"unit","elapsedSeconds":2}]}"#)
        ).html
        #expect(html.components(separatedBy: #"class="duration""#).count == 2)
    }

    @Test func measuredBaselineComparesEachScope() throws {
        let baseline = RunTotals(
            commit: nil, date: Date(timeIntervalSince1970: 1), tests: nil, files: [],
            testGroups: [
                .init(
                    label: "unit", counts: .init(total: 2, failed: 0, skipped: 0), elapsedSeconds: 3
                )
            ],
            elapsedTestSeconds: 4)
        let html = TestsPage(
            title: "Kit", results: try results(), baseline: baseline,
            timing: try timing(
                #"{"elapsedSeconds":6,"groups":[{"label":"unit","elapsedSeconds":2}]}"#)
        ).html
        #expect(html.contains(#"<strong class="change up">1.0 s faster</strong>"#))
        #expect(html.contains(#"<strong class="change down">2.0 s slower</strong>"#))
    }

    @Test func measuredRunSkipsLegacyDurationComparison() throws {
        let baseline = RunTotals(
            commit: nil, date: Date(timeIntervalSince1970: 1), tests: nil, files: [],
            testGroups: [
                .init(label: "unit", counts: .init(total: 2, failed: 0, skipped: 0), seconds: 3)
            ])
        let html = TestsPage(
            title: "Kit", results: try results(), baseline: baseline,
            timing: try timing(
                #"{"elapsedSeconds":6,"groups":[{"label":"unit","elapsedSeconds":2}]}"#)
        ).html
        #expect(html.contains(#"<p class="test-figure">2.00<span> s</span></p>"#))
        #expect(!html.contains("1.0 s faster"))
        #expect(!html.contains("3.0 s slower"))
    }

    @Test func unavailableReportRetainsMeasuredTimeForAvailableGroups() throws {
        let site = try UnavailableSite(
            title: "Kit", reason: "Failed", commit: nil, subject: nil,
            date: Date(timeIntervalSince1970: 1), results: results(),
            timing: try timing(
                #"{"elapsedSeconds":6,"groups":[{"label":"unit","elapsedSeconds":2},{"label":"missing","elapsedSeconds":3}]}"#
            ))
        let json = try #require(site.files.first { $0.path == RunTotals.fileName }?.contents)
        let totals = try RunTotals(json: Data(json.utf8))
        #expect(totals.elapsedTestSeconds == 6)
        #expect(totals.testGroups?.first?.elapsedSeconds == 2)
        #expect(totals.testGroups?.first?.seconds == nil)
        #expect(totals.testGroups?.count == 1)
        let html = try #require(site.files.first { $0.path == TestsPage.sitePath }?.contents)
        #expect(html.contains(#"<p class="test-figure">2.00<span> s</span></p>"#))
    }
}
