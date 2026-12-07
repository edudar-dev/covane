import Testing

@testable import CovaneCore

extension Site {
    @Suite struct SecretRedactorTests {
        @Test func redactsURLCredentials() {
            let input = "fetch failed: https://alice:s3cr3t@example.com/path and http://tok@host/a"
            let redacted = SecretRedactor.redact(input)

            #expect(!redacted.contains("alice"))
            #expect(!redacted.contains("s3cr3t"))
            #expect(!redacted.contains("tok@"))
            #expect(redacted.contains("https://***:***@example.com/path"))
            #expect(redacted.contains("http://***@host/a"))
        }

        @Test func redactsEmptyUsernameAndEmailUsernameURLCredentials() {
            let emptyUser = "git clone https://:ghp_secret@github.com/org/repo.git"
            let emailUser = "fetch https://alice@corp.com:secret@host/repo.git"

            let redactedEmpty = SecretRedactor.redact(emptyUser)
            #expect(!redactedEmpty.contains("ghp_secret"))
            #expect(redactedEmpty == "git clone https://***:***@github.com/org/repo.git")

            let redactedEmail = SecretRedactor.redact(emailUser)
            #expect(!redactedEmail.contains("alice"))
            #expect(!redactedEmail.contains("corp.com"))
            #expect(!redactedEmail.contains("secret"))
            #expect(redactedEmail == "fetch https://***:***@host/repo.git")
        }

        @Test func leavesPlainEmailsAndURLsWithoutCredentialsAlone() {
            let input = "contact dev@example.com or see https://example.com/covane/index.html"
            #expect(SecretRedactor.redact(input) == input)
        }

        @Test(arguments: [
            "https://s3.amazonaws.com/b/k?X-Amz-Signature=deadbeef&X-Amz-Credential=AKIA123/us&X-Amz-Security-Token=tok123",
            "https://acct.blob.core.windows.net/c/b?sv=2021&sig=abc%2B123%3D&se=2026",
            "https://storage.googleapis.com/b/o?access_token=ya29.secret&TOKEN=xyz&Key=mykey",
        ])
        func redactsSensitiveQueryParametersCaseInsensitively(url: String) {
            let redacted = SecretRedactor.redact(url)

            #expect(!redacted.contains("deadbeef"))
            #expect(!redacted.contains("AKIA123"))
            #expect(!redacted.contains("tok123"))
            #expect(!redacted.contains("abc%2B123%3D"))
            #expect(!redacted.contains("ya29.secret"))
            #expect(!redacted.contains("xyz"))
            #expect(!redacted.contains("mykey"))
            #expect(redacted.contains("=***"))
        }

        @Test func redactsAuthorizationHeaders() {
            let input = "Authorization: Bearer eyJhbGciOi\nauthorization: Basic dXNlcjpwYXNz"
            let redacted = SecretRedactor.redact(input)

            #expect(!redacted.contains("eyJhbGciOi"))
            #expect(!redacted.contains("dXNlcjpwYXNz"))
            #expect(redacted == "Authorization: ***\nauthorization: ***")
        }

        @Test func redactsAzureConnectionSecrets() {
            let input =
                "DefaultEndpointsProtocol=https;AccountName=covane;AccountKey=abc==def;SharedAccessSignature=sv=2022&sig=xyz"
            let redacted = SecretRedactor.redact(input)

            #expect(!redacted.contains("abc==def"))
            #expect(!redacted.contains("sv=2022&sig=xyz"))
            #expect(redacted.contains("AccountName=covane;"))
            #expect(redacted.contains("AccountKey=***;"))
            #expect(redacted.contains("SharedAccessSignature=***"))
        }

        @Test func redactsQuotedAzureConnectionSecrets() {
            let input =
                #"AccountKey="sec;ret" SharedAccessSignature='sv=2022&sp=r'"#
            let redacted = SecretRedactor.redact(input)

            #expect(!redacted.contains("sec;ret"))
            #expect(!redacted.contains("sv=2022&sp=r"))
            #expect(redacted == "AccountKey=*** SharedAccessSignature=***")
        }

        @Test func redactsAWSAccessKeyIDs() {
            let input = "key AKIAIOSFODNN7EXAMPLE and temp ASIA1234567890ABCDEF failed"
            let redacted = SecretRedactor.redact(input)

            #expect(!redacted.contains("AKIAIOSFODNN7EXAMPLE"))
            #expect(!redacted.contains("ASIA1234567890ABCDEF"))
            #expect(redacted == "key *** and temp *** failed")
        }
    }
}
