import Testing

@testable import CovaneCore

extension Site {
    @Suite struct PublishDestinationTests {
        @Test(arguments: [
            ("build/pages", "build/pages"),
            ("build/pages/", "build/pages"),
            ("/var/www/covane//", "/var/www/covane"),
            ("/", "/"),
            ("C:\\build\\pages\\", "C:\\build\\pages"),
            ("C:/build/pages/", "C:/build/pages"),
            ("C:\\", "C:\\"),
            ("\\\\server\\share\\", "\\\\server\\share"),
        ])
        func parsesLocalAndWindowsPaths(input: String, expected: String) throws {
            #expect(try PublishDestination(parsing: input) == .directory(expected))
        }

        @Test(arguments: [
            ("s3://my-bucket", "my-bucket", nil, nil),
            ("s3://my-bucket/covane/pages/", "my-bucket", "covane/pages", nil),
            ("https://my-bucket.s3.amazonaws.com", "my-bucket", nil, nil),
            ("https://my-bucket.s3.us-west-2.amazonaws.com/docs/", "my-bucket", "docs", nil),
            ("https://s3.amazonaws.com/my-bucket/covane/", "my-bucket", "covane", nil),
            ("https://s3.eu-central-1.amazonaws.com/my-bucket", "my-bucket", nil, nil),
            (
                "https://s3.example.com.s3.amazonaws.com/docs/",
                "s3.example.com", "docs", nil
            ),
            (
                "https://s3.example.com.s3.us-east-1.amazonaws.com/docs/",
                "s3.example.com", "docs", nil
            ),
            (
                "https://my.s3.bucket.s3.us-west-2.amazonaws.com/docs/",
                "my.s3.bucket", "docs", nil
            ),
            (
                "https://acct123.r2.cloudflarestorage.com/covane-bucket/site/",
                "covane-bucket", "site", "https://acct123.r2.cloudflarestorage.com"
            ),
        ])
        func parsesS3AndR2Destinations(
            input: String, bucket: String, prefix: String?, endpoint: String?
        ) throws {
            #expect(
                try PublishDestination(parsing: input)
                    == .s3(bucket: bucket, prefix: prefix, endpointURL: endpoint))
        }

        @Test(arguments: [
            ("gs://covane-bucket", "covane-bucket", nil),
            ("gs://covane-bucket/reports/main/", "covane-bucket", "reports/main"),
            ("https://storage.googleapis.com/covane-bucket", "covane-bucket", nil),
            ("https://storage.googleapis.com/covane-bucket/sub/", "covane-bucket", "sub"),
        ])
        func parsesGCSDestinations(input: String, bucket: String, prefix: String?) throws {
            #expect(
                try PublishDestination(parsing: input) == .gcs(bucket: bucket, prefix: prefix))
        }

        @Test(arguments: [
            (
                "wasbs://site@myacct.blob.core.windows.net",
                "myacct", "site", nil, "blob.core.windows.net"
            ),
            (
                "wasbs://site@myacct.blob.core.usgovcloudapi.net/covane/",
                "myacct", "site", "covane", "blob.core.usgovcloudapi.net"
            ),
            (
                "https://myacct.blob.core.chinacloudapi.cn/site/reports/",
                "myacct", "site", "reports", "blob.core.chinacloudapi.cn"
            ),
            (
                "https://myacct.blob.core.windows.net/site",
                "myacct", "site", nil, "blob.core.windows.net"
            ),
        ])
        func parsesAzureBlobDestinations(
            input: String, account: String, container: String, prefix: String?, suffix: String
        ) throws {
            #expect(
                try PublishDestination(parsing: input)
                    == .azureBlob(
                        account: account, container: container, prefix: prefix,
                        endpointSuffix: suffix))
        }

        @Test(arguments: [
            ("", PublishDestinationError.emptyPath),
            ("   \n", PublishDestinationError.emptyPath),
            ("http://example.com/bucket", PublishDestinationError.unsupportedScheme("http")),
            ("ftp://example.com/bucket", PublishDestinationError.unsupportedScheme("ftp")),
            ("https://example.com/bucket", PublishDestinationError.unrecognizedHost("example.com")),
            (
                "https://s3...amazonaws.com/my-bucket",
                PublishDestinationError.unrecognizedHost("s3...amazonaws.com")
            ),
            (
                "https://my-bucket.s3.foo.bar.amazonaws.com/docs",
                PublishDestinationError.unrecognizedHost("my-bucket.s3.foo.bar.amazonaws.com")
            ),
            ("s3://", PublishDestinationError.missingBucketOrContainer("s3://")),
            (
                "https://s3.amazonaws.com/",
                PublishDestinationError.missingBucketOrContainer("https://s3.amazonaws.com/")
            ),
            (
                "https://acct.r2.cloudflarestorage.com",
                PublishDestinationError.missingBucketOrContainer(
                    "https://acct.r2.cloudflarestorage.com")
            ),
            (
                "https://storage.googleapis.com",
                PublishDestinationError.missingBucketOrContainer("https://storage.googleapis.com")
            ),
            (
                "wasbs://myacct.blob.core.windows.net/site",
                PublishDestinationError.missingBucketOrContainer(
                    "wasbs://myacct.blob.core.windows.net/site")
            ),
            (
                "https://myacct.blob.core.windows.net/",
                PublishDestinationError.missingBucketOrContainer(
                    "https://myacct.blob.core.windows.net/")
            ),
        ])
        func rejectsInvalidDestinations(input: String, expectedError: PublishDestinationError) {
            #expect(throws: expectedError) {
                try PublishDestination(parsing: input)
            }
        }
    }
}
