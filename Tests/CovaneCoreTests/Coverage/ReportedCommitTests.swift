import CovaneCore
import Testing

private let headHash = "0123456789abcdef0123456789abcdef01234567"
private let headShortHash = "0123456"
private let headLog = "\(headHash)\nFix sorting\n"

extension Coverage {
    @Suite struct ReportedCommitTests {
        private struct NoRepository: Error, CustomStringConvertible {
            let description = "fatal: not a git repository"
        }

        @Test func takesHeadsShortCommitAndSubjectWhenNeitherIsNamed() {
            let reported = ReportedCommit(commit: nil, subject: nil) { _ in headLog }

            #expect(reported.commit == headShortHash)
            #expect(reported.subject == "Fix sorting")
            #expect(reported.omissionNote == nil)
        }

        @Test func handlesCRLFGitLogOutput() {
            let reported = ReportedCommit(commit: nil, subject: nil) { _ in
                "\(headHash)\r\nFix sorting\r\n"
            }

            #expect(reported.commit == headShortHash)
            #expect(reported.subject == "Fix sorting")
            #expect(reported.omissionNote == nil)
        }

        @Test func aNamedCommitIsKeptAsGivenAndTheSubjectComesFromHead() {
            let reported = ReportedCommit(commit: "feedfacecafe", subject: nil) { _ in headLog }

            #expect(reported.commit == "feedfacecafe")
            #expect(reported.subject == "Fix sorting")
        }

        @Test func aNamedSubjectIsKeptAndTheCommitComesFromHead() {
            let reported = ReportedCommit(commit: nil, subject: "Release") { _ in headLog }

            #expect(reported.commit == headShortHash)
            #expect(reported.subject == "Release")
        }

        @Test func gitIsNotRunWhenBothAreNamed() {
            var gitRuns = 0

            _ = ReportedCommit(commit: "abc1234", subject: "Release") { _ in
                gitRuns += 1
                return headLog
            }

            #expect(gitRuns == 0)
        }

        @Test func aHeadWithoutAMessageGivesNoSubject() {
            let reported = ReportedCommit(commit: nil, subject: nil) { _ in "\(headHash)\n\n" }

            #expect(reported.commit == headShortHash)
            #expect(reported.subject == nil)
        }

        @Test func withoutAReadableHeadBothAreLeftOutAndGitsReasonIsNoted() {
            let reported = ReportedCommit(commit: nil, subject: nil) { _ in throw NoRepository() }

            #expect(reported.commit == nil)
            #expect(reported.subject == nil)
            #expect(
                reported.omissionNote
                    == "left out the commit and subject, since git can't read HEAD here: "
                    + "fatal: not a git repository")
        }

        @Test func withoutAReadableHeadANamedCommitStays() {
            let reported = ReportedCommit(commit: "abc1234", subject: nil) { _ in
                throw NoRepository()
            }

            #expect(reported.commit == "abc1234")
            #expect(
                reported.omissionNote
                    == "left out the subject, since git can't read HEAD here: fatal: not a git repository"
            )
        }

        @Test func withoutAReadableHeadANamedSubjectStays() {
            let reported = ReportedCommit(commit: nil, subject: "Release") { _ in
                throw NoRepository()
            }

            #expect(reported.subject == "Release")
            #expect(
                reported.omissionNote
                    == "left out the commit, since git can't read HEAD here: fatal: not a git repository"
            )
        }

    }
}
