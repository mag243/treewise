#!/usr/bin/env bash
# Checks that a commit may be published and prints its tag (ADR 0201).
#
# Usage: tools/release_source.sh beta|release|release-without-beta <version> <repository> <modules>
#   beta                  HEAD carries v<version>-beta.<n>: a test version.
#   release               HEAD carries v<version>, and both repositories are the same as at
#                         the newest test version, but for CHANGELOG.md: what is released
#                         is what was tested.
#   release-without-beta  the tag alone: a pressing fault in the last release.
#
# <modules> is the repository of the private add-ons, which are part of the app: a test
# version leaves its own tag there, on this Mac only.
set -euo pipefail
# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

kind="${1:-}" version="${2:-}" repository="${3:-}" modules="${4:-}"
[[ -n "$modules" ]] || fail "Usage: tools/release_source.sh beta|release|release-without-beta <version> <repository> <modules>"

# The newest test version's tag of the version, or nothing.
newest_beta() {
  git -C "$repository" tag --list "v$version-beta.*" --sort=-v:refname "$@" | head -n 1
}

for source in "$repository" "$modules"; do
  [[ -z "$(git -C "$source" status --porcelain)" ]] \
    || fail "$(basename "$source") has changes; commit them first."
done

case "$kind" in
  beta)
    tag="$(newest_beta --points-at HEAD)"
    [[ -n "$tag" ]] || fail "HEAD has no tag v$version-beta.<number>; so there is no test version to publish. Tag it first."
    [[ "$tag" == "$(newest_beta)" ]] || fail "HEAD is $tag, and $(newest_beta) is newer."
    ;;
  release | release-without-beta)
    tag="v$version"
    [[ "$(git -C "$repository" rev-parse --quiet --verify "$tag^{commit}")" == "$(git -C "$repository" rev-parse HEAD)" ]] \
      || fail "HEAD has no tag $tag; tag the release first: git tag $tag"
    if [[ "$kind" == release ]]; then
      beta="$(newest_beta)"
      [[ -n "$beta" ]] || fail "$version had no test version. Publish one first, or use --without-beta for a pressing fault."
      git -C "$repository" diff --quiet "$beta" HEAD -- . ':(exclude)CHANGELOG.md' \
        || fail "The code differs from $beta, so what would be released was not tested. Publish another test version first."
      git -C "$modules" rev-parse --quiet --verify "$beta^{commit}" >/dev/null \
        || fail "The add-ons have no tag $beta, so whether they are those tested is not known."
      git -C "$modules" diff --quiet "$beta" HEAD -- . \
        || fail "The add-ons differ from $beta. Publish another test version first."
    fi
    ;;
  *) fail "Unknown kind: $kind" ;;
esac
printf '%s\n' "$tag"
