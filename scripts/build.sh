#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../upstream.env
source "$ROOT_DIR/upstream.env"

BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/.build}"
ARCHIVE="$BUILD_DIR/upstream-$UPSTREAM_COMMIT.tar.gz"
UNPACK_DIR="$BUILD_DIR/unpack"
SRC_DIR="$UNPACK_DIR/list-git-branches-parameter-plugin-$UPSTREAM_COMMIT"
DIST_DIR="$ROOT_DIR/dist"
HPI_NAME="list-git-branches-parameter-$PLUGIN_VERSION.hpi"
PATCH_FILE="$ROOT_DIR/patches/agent-support.patch"

log() {
    printf '[build] %s\n' "$*"
}

die() {
    printf '[build] ERROR: %s\n' "$*" >&2
    exit 1
}

for command_name in curl tar patch mvn; do
    command -v "$command_name" >/dev/null 2>&1 \
        || die "required command not found: $command_name"
done

if command -v shasum >/dev/null 2>&1; then
    checksum_tool="shasum"
elif command -v sha256sum >/dev/null 2>&1; then
    checksum_tool="sha256sum"
else
    die "required command not found: shasum or sha256sum"
fi

[[ -f "$PATCH_FILE" ]] || die "patch not found: $PATCH_FILE"

mkdir -p "$BUILD_DIR"
archive_url="https://codeload.github.com/jenkinsci/list-git-branches-parameter-plugin/tar.gz/$UPSTREAM_COMMIT"
log "Downloading upstream $UPSTREAM_TAG ($UPSTREAM_COMMIT)"
curl -fL --retry 3 --connect-timeout 20 -o "$ARCHIVE" "$archive_url" \
    || die "failed to download $archive_url"

if [[ "$checksum_tool" == "shasum" ]]; then
    actual_sha256="$(shasum -a 256 "$ARCHIVE")"
else
    actual_sha256="$(sha256sum "$ARCHIVE")"
fi
actual_sha256="${actual_sha256%% *}"
[[ "$actual_sha256" == "$UPSTREAM_SHA256" ]] \
    || die "SHA-256 mismatch: expected $UPSTREAM_SHA256, got $actual_sha256"
log "Archive checksum verified"

rm -rf "$UNPACK_DIR"
mkdir -p "$UNPACK_DIR"
tar -xzf "$ARCHIVE" -C "$UNPACK_DIR"
[[ -f "$SRC_DIR/pom.xml" ]] || die "unexpected archive layout: $SRC_DIR/pom.xml is missing"

log "Applying agent-support patch"
patch --dry-run -p1 -d "$SRC_DIR" < "$PATCH_FILE"
patch -p1 -d "$SRC_DIR" < "$PATCH_FILE"

grep -Fq "<version>$PLUGIN_VERSION</version>" "$SRC_DIR/pom.xml" \
    || die "patch verification failed: pom.xml does not contain $PLUGIN_VERSION"
help_file="$SRC_DIR/src/main/resources/com/syhuang/hudson/plugins/listgitbranchesparameter/ListGitBranchesParameterDefinition/help-agentNode.html"
[[ -f "$help_file" ]] \
    || die "patch verification failed: help-agentNode.html was not created"

log "Building and testing with Maven"
(
    cd "$SRC_DIR"
    mvn -B -ntp clean package
)

built_hpi="$SRC_DIR/target/list-git-branches-parameter.hpi"
[[ -f "$built_hpi" ]] || die "expected HPI not found: $built_hpi"

mkdir -p "$DIST_DIR"
cp "$built_hpi" "$DIST_DIR/$HPI_NAME"
printf '\nHPI built successfully:\n%s\n' "$DIST_DIR/$HPI_NAME"
