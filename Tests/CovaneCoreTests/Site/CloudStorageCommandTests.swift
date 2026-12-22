import Testing

@testable import CovaneCore

extension Site {
    @Suite struct CloudStorageCommandTests {
        private typealias Cmd = CloudStorageCommand
        private static let s3Root = CloudStorageTarget.s3(
            bucket: "b", prefix: nil, endpointURL: nil)
        private static let r2Prefixed = CloudStorageTarget.s3(
            bucket: "b", prefix: "covane/site", endpointURL: "https://acct.r2.cloudflarestorage.com"
        )
        private static let gcsRoot = CloudStorageTarget.gcs(bucket: "b", prefix: nil)
        private static let gcsPrefixed = CloudStorageTarget.gcs(bucket: "b", prefix: "reports/main")
        private static let azureRoot = CloudStorageTarget.azureBlob(
            account: "acct", container: "site", prefix: nil, endpointSuffix: "blob.core.windows.net"
        )
        private static let azureGov = CloudStorageTarget.azureBlob(
            account: "acct", container: "site", prefix: "covane/docs",
            endpointSuffix: "blob.core.usgovcloudapi.net")

        private func expectAll(_ cases: [(Cmd?, String, String)]) {
            for (command, executable, spaceSeparatedArgs) in cases {
                let args = spaceSeparatedArgs.split(separator: " ").map(String.init)
                #expect(command == Cmd(executable: executable, arguments: args))
            }
        }

        @Test func rejectsLocalDirectoryAndConvertsCloudDestinations() throws {
            #expect(throws: CloudStorageCommandError.localDirectoryNotSupported("build/pages")) {
                try CloudStorageTarget(.directory("build/pages"))
            }
            #expect(
                try CloudStorageTarget(.s3(bucket: "b", prefix: "p", endpointURL: nil))
                    == .s3(bucket: "b", prefix: "p", endpointURL: nil))
            #expect(try CloudStorageTarget(.gcs(bucket: "b", prefix: nil)) == Self.gcsRoot)
            #expect(
                try CloudStorageTarget(
                    .azureBlob(
                        account: "acct", container: "site", prefix: nil,
                        endpointSuffix: "blob.core.windows.net")) == Self.azureRoot)
        }

        @Test func buildsS3AndR2Commands() {
            let r2 = "--endpoint-url https://acct.r2.cloudflarestorage.com"
            #expect(Cmd.listTotals(in: Self.s3Root) == nil)
            expectAll([
                (Cmd.reachabilityCheck(for: Self.s3Root), "aws", "s3 ls s3://b/"),
                (Cmd.reachabilityCheck(for: Self.r2Prefixed), "aws", "s3 ls s3://b/ \(r2)"),
                (
                    Cmd.fetchTotalsBatch(from: Self.s3Root, into: "/t"), "aws",
                    "s3 sync s3://b/tests /t --exclude * --include */totals.json"
                ),
                (
                    Cmd.fetchTotalsBatch(from: Self.r2Prefixed, into: "/t"), "aws",
                    "s3 sync s3://b/covane/site/tests /t --exclude * --include */totals.json \(r2)"
                ),
                (
                    Cmd.downloadFile(
                        from: Self.s3Root, remoteRelativePath: "tests/a/totals.json", to: "/a"),
                    "aws", "s3 cp s3://b/tests/a/totals.json /a"
                ),
                (
                    Cmd.uploadRunFolder(from: "/run", commitFolder: "abc", to: Self.r2Prefixed),
                    "aws", "s3 sync /run s3://b/covane/site/tests/abc --delete \(r2)"
                ),
                (
                    Cmd.uploadFile(
                        from: "/i.html", remoteRelativePath: "tests/index.html", to: Self.s3Root),
                    "aws", "s3 cp /i.html s3://b/tests/index.html"
                ),
                (
                    Cmd.deleteRunFolder("old", from: Self.r2Prefixed), "aws",
                    "s3 rm s3://b/covane/site/tests/old --recursive \(r2)"
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.s3Root), "aws",
                    "s3 sync /site s3://b --delete --exclude .git/* --exclude .git --exclude .nojekyll"
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.r2Prefixed), "aws",
                    "s3 sync /site s3://b/covane/site --delete --exclude .git/* --exclude .git --exclude .nojekyll \(r2)"
                ),
            ])
            #expect(
                Cmd.uploadRunFolder(from: "/my site/run", commitFolder: "abc", to: Self.s3Root)
                    == Cmd(
                        executable: "aws",
                        arguments: ["s3", "sync", "/my site/run", "s3://b/tests/abc", "--delete"]))
        }

        @Test func buildsGCSCommands() {
            #expect(Cmd.fetchTotalsBatch(from: Self.gcsRoot, into: "/t") == nil)
            expectAll([
                (Cmd.reachabilityCheck(for: Self.gcsRoot), "gcloud", "storage ls gs://b"),
                (
                    Cmd.listTotals(in: Self.gcsRoot), "gcloud",
                    "storage ls gs://b/tests/*/totals.json"
                ),
                (
                    Cmd.listTotals(in: Self.gcsPrefixed), "gcloud",
                    "storage ls gs://b/reports/main/tests/*/totals.json"
                ),
                (
                    Cmd.downloadFile(
                        from: Self.gcsPrefixed, remoteRelativePath: "tests/a/totals.json", to: "/a"
                    ), "gcloud", "storage cp gs://b/reports/main/tests/a/totals.json /a"
                ),
                (
                    Cmd.uploadRunFolder(from: "/run", commitFolder: "abc", to: Self.gcsPrefixed),
                    "gcloud",
                    "storage rsync /run gs://b/reports/main/tests/abc --recursive --delete-unmatched-destination-objects"
                ),
                (
                    Cmd.uploadFile(
                        from: "/r.css", remoteRelativePath: "tests/report.css", to: Self.gcsRoot),
                    "gcloud", "storage cp /r.css gs://b/tests/report.css"
                ),
                (
                    Cmd.deleteRunFolder("old", from: Self.gcsPrefixed), "gcloud",
                    "storage rm gs://b/reports/main/tests/old --recursive"
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.gcsRoot), "gcloud",
                    #"storage rsync /site gs://b --recursive --delete-unmatched-destination-objects --exclude=^(\.git(/.*)?|\.nojekyll)$"#
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.gcsPrefixed), "gcloud",
                    #"storage rsync /site gs://b/reports/main --recursive --delete-unmatched-destination-objects --exclude=^(\.git(/.*)?|\.nojekyll)$"#
                ),
            ])
        }

        @Test func buildsAzureCommands() {
            let pub = "--account-name acct"
            let gov = "--account-name acct --blob-endpoint https://acct.blob.core.usgovcloudapi.net"
            let govSync =
                "--account-name acct --service-endpoint https://acct.blob.core.usgovcloudapi.net"
            #expect(Cmd.listTotals(in: Self.azureRoot) == nil)
            expectAll([
                (
                    Cmd.reachabilityCheck(for: Self.azureRoot), "az",
                    "storage container exists --name site \(pub)"
                ),
                (
                    Cmd.reachabilityCheck(for: Self.azureGov), "az",
                    "storage container exists --name site \(gov)"
                ),
                (
                    Cmd.fetchTotalsBatch(from: Self.azureRoot, into: "/t"), "az",
                    "storage blob download-batch --destination /t --source site --pattern tests/*/totals.json --overwrite \(pub)"
                ),
                (
                    Cmd.fetchTotalsBatch(from: Self.azureGov, into: "/t"), "az",
                    "storage blob download-batch --destination /t --source site --pattern covane/docs/tests/*/totals.json --overwrite \(gov)"
                ),
                (
                    Cmd.downloadFile(
                        from: Self.azureRoot, remoteRelativePath: "tests/a/totals.json", to: "/a"),
                    "az",
                    "storage blob download --file /a --container-name site --name tests/a/totals.json \(pub)"
                ),
                (
                    Cmd.uploadRunFolder(from: "/run", commitFolder: "abc", to: Self.azureGov), "az",
                    "storage blob sync --source /run --container site --destination covane/docs/tests/abc --delete-destination true \(govSync)"
                ),
                (
                    Cmd.uploadFile(
                        from: "/i.html", remoteRelativePath: "index.html", to: Self.azureGov),
                    "az",
                    "storage blob upload --file /i.html --container-name site --name covane/docs/index.html --overwrite \(gov)"
                ),
                (
                    Cmd.deleteRunFolder("old", from: Self.azureGov), "az",
                    "storage blob delete-batch --source site --pattern covane/docs/tests/old/* \(gov)"
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.azureRoot), "az",
                    "storage blob sync --source /site --container site --delete-destination true --exclude-path .git;.nojekyll \(pub)"
                ),
                (
                    Cmd.mirrorDirectory(from: "/site", to: Self.azureGov), "az",
                    "storage blob sync --source /site --container site --destination covane/docs --delete-destination true --exclude-path .git;.nojekyll \(govSync)"
                ),
            ])
        }

        @Test func uploadingWithHeadersSetsContentTypeAndCacheLifetime() {
            let headers = ObjectHeaders(contentType: "image/svg+xml", cacheControl: "max-age=60")
            func upload(to target: CloudStorageTarget) -> Cmd {
                Cmd.uploadFile(
                    from: "/b.svg", remoteRelativePath: "badge.svg", to: target, headers: headers)
            }
            let flags = "--content-type image/svg+xml --cache-control max-age=60"
            expectAll([
                (upload(to: Self.s3Root), "aws", "s3 cp /b.svg s3://b/badge.svg \(flags)"),
                (
                    upload(to: Self.r2Prefixed), "aws",
                    "s3 cp /b.svg s3://b/covane/site/badge.svg \(flags) --endpoint-url https://acct.r2.cloudflarestorage.com"
                ),
                (
                    upload(to: Self.gcsPrefixed), "gcloud",
                    "storage cp /b.svg gs://b/reports/main/badge.svg \(flags)"
                ),
                (
                    upload(to: Self.azureGov), "az",
                    "storage blob upload --file /b.svg --container-name site --name covane/docs/badge.svg --overwrite --content-type image/svg+xml --content-cache-control max-age=60 --account-name acct --blob-endpoint https://acct.blob.core.usgovcloudapi.net"
                ),
            ])
        }

        @Test func passesNoCacheControlWithoutHeaders() {
            for target in [Self.s3Root, Self.r2Prefixed, Self.gcsPrefixed, Self.azureGov] {
                let commands = [
                    Cmd.reachabilityCheck(for: target),
                    Cmd.downloadFile(
                        from: target, remoteRelativePath: "tests/a/totals.json", to: "/t"),
                    Cmd.uploadRunFolder(from: "/run", commitFolder: "abc", to: target),
                    Cmd.uploadFile(from: "/i.html", remoteRelativePath: "index.html", to: target),
                    Cmd.deleteRunFolder("old", from: target),
                    Cmd.mirrorDirectory(from: "/site", to: target),
                ]
                for command in commands {
                    #expect(!command.arguments.contains("--cache-control"))
                }
            }
        }
    }
}
