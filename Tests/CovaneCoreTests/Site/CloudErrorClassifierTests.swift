import Testing

@testable import CovaneCore

extension Site {
    @Suite struct CloudErrorClassifierTests {
        @Test(arguments: [
            "curl: (28) Operation timed out after 30001 milliseconds",
            "Request timeout waiting for storage endpoint",
            "connect ETIMEDOUT 10.0.0.1:443",
            "ErrorCode:OperationTimedOut",
            "ErrorCode:ServerBusy",
            "HTTP/1.1 429 Too Many Requests",
            "An error occurred (SlowDown) when calling PutObject: Please reduce your request rate.",
            "An error occurred (Throttling): Rate exceeded",
            "500 Internal Server Error",
            "502 Bad Gateway",
            "HTTP 503 Service Unavailable",
            "504 Gateway Timeout",
            "An error occurred (InternalError): We encountered an internal error.",
            "An error occurred (ServiceUnavailable): Please try again.",
            "read tcp: connection reset by peer",
            "ECONNRESET",
            "write: broken pipe",
            "unexpected EOF",
            "Temporary failure in name resolution",
            "curl: (6) Could not resolve host: s3.amazonaws.com",
            "getaddrinfo EAI_AGAIN storage.googleapis.com",
        ])
        func classifiesTransientStorageAndNetworkFailuresAsRetryable(message: String) {
            #expect(CloudErrorClassifier.isTransient(message))
        }

        @Test(arguments: [
            "",
            "aws: command not found",
            "env: az: No such file or directory",
            "HTTP 403 Forbidden",
            "An error occurred (AccessDenied) when calling GetObject: Access Denied",
            "InvalidAccessKeyId: The AWS Access Key Id you provided does not exist",
            "HTTP 404 Not Found",
            "An error occurred (NoSuchBucket): The specified bucket does not exist",
            "An error occurred (NoSuchKey): The specified key does not exist",
            "An error occurred (NoSuchKey): tests/500/totals.json",
            "HTTP 404 Not Found: gs://covane-503/index.html",
            "HTTP 403 Forbidden: bucket.502.json",
        ])
        func classifiesPermanentErrorsAsNonRetryable(message: String) {
            #expect(!CloudErrorClassifier.isTransient(message))
        }
    }
}
