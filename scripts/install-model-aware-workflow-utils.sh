#!/usr/bin/env bash
# Use exact tested workflow-utils sources until the next public release.
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
utils_dir="$repo_root/.workflow-utils-model-aware"
version="0.3.8-ab6a50d-SNAPSHOT"
ref="ab6a50dbc1582ee2cbfa32b062b2ebea5961d706"
if [[ ! -d "$utils_dir/.git" ]]; then
  git clone --quiet https://github.com/awfl-us/workflow-utils.git "$utils_dir"
fi
test -z "$(git -C "$utils_dir" status --porcelain)" || { echo "Snapshot source checkout is dirty" >&2; exit 1; }
git -C "$utils_dir" fetch --quiet origin "$ref"
git -C "$utils_dir" checkout --quiet --detach "$ref"
test "$(git -C "$utils_dir" rev-parse HEAD)" = "$ref"
grep -Fq "\"workflow-utils\" % \"$version\"" "$repo_root/build.sbt" || { echo "Snapshot pin does not match build.sbt" >&2; exit 1; }
( cd "$utils_dir" && sbt -batch "set ThisBuild / version := \"$version\"" publishLocal )
