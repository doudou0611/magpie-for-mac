#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
if [ -x dist/go/bin/go ]; then PATH="$PWD/dist/go/bin:$PATH"; export PATH; fi
export MAGPIE_MAC_VERSION=$(plutil -extract CFBundleShortVersionString raw dist/magpie.app/Contents/Info.plist)
python3 native/macos/release/configure.py
go test -count=1 -overlay=dist/mac-ui/update/tests.json ./internal/update \
    -run '^(TestMacRelease|TestGitHubOnlyReadsTheChannelFromGitHub|TestGitHubOnlyWithoutAPickIsAnError|TestGitHubOnlyLatestStable|TestGitHubOnlyReadsNotesFromGitHub|TestSourceGitHubNeverAsksTheSite|TestSourceGitHubDownloadsAFeedFileFromGitHub|TestSourceGitHubRefusesWhatIsNotSigned|TestGitHubFallbackRefusesABadSignature|TestGitHubFallbackBindsTheVersion|TestGitHubFallbackNeedsASignatureForOldVersionsToo|TestSignedByOtherKeyRefused|TestTamperedReleaseRefused|TestVerifyMarksAttestedReleases|TestAttestationNoneListedRefused|TestDownloadRefusedWithoutAttestation|TestUpdateWorksFromGitHubWhenTheFeedIsUnreachable)$' -v
