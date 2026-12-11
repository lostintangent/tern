#!/bin/bash
# A tag can arrive while the push to main is still building. A PR build, even
# one for the right commit, must never supply a release.
set -euo pipefail
cd "$(dirname "$0")/.."

retry() {
    echo "::error::$1 Run 'gh workflow run ci.yml --ref $GITHUB_REF_NAME' and retry Release." >&2
    exit 1
}

while :; do
    runs=$(gh run list --repo "$GITHUB_REPOSITORY" --workflow ci.yml --commit "$GITHUB_SHA" \
        --json databaseId,headSha,headBranch,event,status,conclusion |
        jq --arg sha "$GITHUB_SHA" --arg ref "$GITHUB_REF_NAME" '
            [.[] | select(.headSha == $sha and (
                (.event == "push" and .headBranch == "main") or
                (.event == "workflow_dispatch" and (.headBranch == "main" or .headBranch == $ref))
            ))]')
    run=$(jq -r 'map(select(.conclusion == "success"))[0].databaseId // empty' <<< "$runs")
    if [[ -n "$run" ]]; then break; fi
    if jq -e 'length > 0 and all(.status == "completed")' <<< "$runs" >/dev/null; then
        retry "CI did not pass for $GITHUB_SHA."
    fi
    if [[ "$runs" == "[]" ]] && (( SECONDS >= 60 )); then retry "No CI run for $GITHUB_SHA."; fi
    if (( SECONDS >= 1500 )); then retry "Timed out waiting for CI on $GITHUB_SHA."; fi
    echo "Waiting for CI on ${GITHUB_SHA}…"
    sleep 10
done

echo "Taking $GITHUB_SHA from $GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$run"
gh run download "$run" --repo "$GITHUB_REPOSITORY" --name "tern-build-$GITHUB_SHA" \
    --dir .build/archives || retry "The CI artifact is missing or expired."
cd .build/archives
shasum -a 256 -c tern-macos.zip.sha256
test -s tern.dSYM.zip
version=$(cat version)
if [[ "$GITHUB_REF_TYPE" == tag && "$version" != "tern ${GITHUB_REF_NAME#v}" ]]; then
    echo "::error::Tag $GITHUB_REF_NAME doesn't match $version." >&2
    exit 1
fi
echo "$version"
cat tern-macos.zip.sha256
