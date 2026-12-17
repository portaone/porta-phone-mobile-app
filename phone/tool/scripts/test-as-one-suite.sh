#!/usr/bin/env bash
# Runs every test of phone/test as one suite: test/all_test.dart imports each test file as a
# group, so the app compiles once instead of once per file (the per-file `flutter test` spends
# most of its time compiling). Used by the Jenkins check (Dockerfile, phone-test) and the
# lefthook pre-push hook. The tests share one process, so a test that changes global state
# (platform channel mocks, Logger.root.level, the app lifecycle state) restores it in its own
# tearDown. Extra arguments go to `flutter test`.
#
# Run from phone/: bash tool/scripts/test-as-one-suite.sh [--no-pub] [--reporter=...]
set -euo pipefail

cd "$(dirname "$0")/../.."
suite=test/all_test.dart
trap 'rm -f "$suite"' EXIT

files=$(cd test && find . -name '*_test.dart' ! -name all_test.dart | sort)
{
  echo "import 'package:flutter_test/flutter_test.dart';"
  echo "$files" | awk '{printf "import \x27%s\x27 as t%d;\n", $0, NR}'
  echo 'void main() {'
  echo "$files" | awk '{printf "  group(\x27%s\x27, t%d.main);\n", $0, NR}'
  echo '}'
} > "$suite"

flutter test --concurrency=4 "$@" "$suite"
