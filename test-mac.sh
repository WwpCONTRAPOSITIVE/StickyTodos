#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")" && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp/}stickytodos-tests.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun swiftc -parse-as-library -O -D STICKYTODOS_TESTING \
  -target "$(uname -m)-apple-macosx13.0" -framework AppKit -framework SceneKit -framework SwiftUI \
  -o "$test_dir/StoreTests" "$project_dir/Sources/"*.swift \
  "$project_dir/Tests/StoreTests.swift"
"$test_dir/StoreTests" "$@"
