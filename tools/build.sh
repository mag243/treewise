#!/usr/bin/env bash
# Checks, builds, tests, and exports Treewise.
#
# Usage: tools/build.sh [command...]
#   check       Formatting (swift-format), lint (SwiftLint), dependency rules, shellcheck.
#   format      Rewrite Swift code with SwiftLint --fix and swift-format (the only
#               command that changes code).
#   test        Package tests (swift test). Followed by a filter, only matching tests:
#               tools/build.sh test TransferPlannerTests
#   crossvolume The cross-volume tests, on a temporary disk image (hdiutil).
#   coverage    Package tests with code coverage; fails when a module is below its
#               line-coverage target (Core 90 %, FileSystem 75 %, UI 70 %; PLAN.md §9.1).
#   build       Build the macOS app with its tests (compiled, not run) and the iOS
#               app (for the Simulator), Debug.
#   apptest     The macOS app's tests, including the XCUITest smoke tests, without
#               the screenshots. Followed by a filter, only those tests, as
#               Class or Class/testName, several separated by commas:
#               tools/build.sh apptest LaunchTests/testSpaceShowsQuickLook
#   iostest     The package tests on the pinned iOS Simulator (tools/versions.env), so
#               the shared code is tested on iOS too (M6a).
#   iosuitest   The iPad app's UI tests on the pinned iOS Simulator (ADR 0114), out of
#               sight. Followed by a filter, as apptest; `iosuitest --show [filter]` opens
#               the Simulator app first, to watch; `--11inch` runs them on the UI review's
#               smaller iPad on the newest iOS instead, and `--iphone` runs the iPhone's
#               UI tests (IPhoneTests) on the pinned iPhone (ADR 0132), `--iphone-newest`
#               on the newest iOS (ADR 0213), and `--duo` the iPhone Duo's (DuoTests) on
#               the pinned Duo (ADR 0133); `--ios 26.5` on the review's iPad on that
#               iOS, made the first time from an installed runtime;
#               `--skip-idle` skips XCUITest's wait for the app to come to rest on iOS 27
#               and later, which takes a minute while a context menu is open (ADR 0115),
#               for a quick look; a run without it is the one that counts.
#   iosreview   The iPad's UI review (ADR 0115): its screens in landscape and portrait,
#               on the pinned iPad, a smaller one on the newest iOS and the iPhone (versions.env),
#               checked for quirks as uireview does, with a screenshot of each in
#               build/ui-review-ipad/index.html. Followed by a screen (start, browser, names, settings, templates, folders,
#               following or search), `all` for light and dark, and `--show` to watch.
#   appstorescreenshots  The App Store screenshots (ADR 0118, 0145) on the pinned 13-inch
#               iPad, in English, Dutch and German, in build/appstore/screenshots/ipad/,
#               for tools/appstore/upload.py; `--iphone` on the iPhone 16 Pro, `--duo`
#               on the iPhone Duo, folded and open; `--show` to watch; `--dark` in dark
#               mode, in build/appstore/screenshots-dark/, for the header's artwork.
#   appstoreartwork  The App Store's artwork (ADR 0174), the product page's header and the
#               search result, in English, Dutch and German, in build/appstore/artwork/:
#               the tree of tools/appstore/artwork/ beside the iPad's and the iPhone's
#               first dark screenshot, which `appstorescreenshots --dark` and
#               `appstorescreenshots --iphone --dark` make first.
#   duo         Folds or reads the pinned iPhone Duo simulator through duoctl (ADR 0145),
#               booted first: `duo open`, `duo close`, `duo state`; every word after duo
#               goes to duoctl.
#   run         Build the macOS app and start it. Every word after run goes to the
#               app: tools/build.sh run -TreewiseRoot /tmp/fixture. `run sandbox`
#               starts it confined to the sandbox volumes, attached first (ADR 0019).
#   run-official The same as run, with the official build from the private workspace
#               (ADR 0057): tools/build.sh run-official sandbox.
#   preview     The official build with the add-ons that are not released yet, from
#               Preview.xcworkspace in treewise-modules: no release is built from it.
#   run-preview The same as run, with that build: tools/build.sh run-preview sandbox.
#   package     Release archive of the official macOS app, from the workspace in
#               treewise-modules with its paid add-on (ADR 0087), signed with the Developer ID,
#               notarized and stapled, zipped as build/release/Treewise-<version>-<build>.zip,
#               and a notarized .dmg beside it (ADR 0014, ADR 0030, ADR 0034).
#               Notarizes with the keychain profile treewise-notary
#               (TREEWISE_NOTARY_PROFILE), or with NOTARY_KEY_PATH, NOTARY_KEY_ID and
#               NOTARY_ISSUER_ID when they are set.
#   publish     Release from this Mac (ADR 0035): checks that the tree is clean, that the
#               tag v<MARKETING_VERSION> points at HEAD, here and on GitHub, and that the
#               code is that of the newest test version, runs package, then
#               tools/publish.sh: GitHub Release, appcast and download link on the site
#               branch, and the Homebrew cask. It pushes to GitHub: the owner runs it.
#               `publish beta` publishes the tag v<version>-beta.<n> as a test version,
#               for those who receive them; the site's link and the cask stay.
#               --without-beta releases a pressing fault's repair untested (ADR 0201).
#   export      Release archive and Developer ID export of the official macOS app ->
#               build/TreewiseMac/, with tools/ExportOptions-mac.plist; not notarized.
#   quick       check + test: the gate for a step that leaves the apps alone.
#   verify      check + test + build: the gate for a change to an app. Leaves the
#               screen alone (ADR 0028).
#   ci          check + test + build + official + apptest + uireview + previewreview +
#               iosreview + iosuitest on the iPad and the iPhone (ADR 0152, ADR 0191,
#               ADR 0196): when the owner says the UI tests may take the screen, and before
#               a release. The default. What takes the screen comes before the simulators.
#   all         ci + export.
#   official    The official build (ADR 0057): the macOS app from the workspace in the
#               private treewise-modules folder beside this one (TREEWISE_MODULES_DIR),
#               with its own DerivedData, then the private packages' tests, and a check
#               that the catalog lists a paid module.
#   screenshots The download page's screenshots (ADR 0041): makes the sandbox volumes
#               afresh, runs ScreenshotTests on them and saves the images as
#               build/screenshots/<name>.png. Takes the screen, as ci does.
#   demovideos  The demo videos (ADR 0158): DemoVideoTests plays each scene on fresh
#               sandbox volumes, and each scene's window is cut out of XCTest's screen
#               recording as build/demovideos/<scene>.mp4, <scene>-animated.webp and
#               <scene>.png. Followed by a scene, explorer, git, commands or names, only
#               that one. Needs ffmpeg and img2webp. Takes the screen.
#   reviewvideo The tour video for App Review (ADR 0179): ReviewVideoTests walks over the
#               sample files on the review's 11-inch iPad simulator, and the walk is cut
#               out of XCTest's screen recording as build/reviewvideo/tour.mp4, with its
#               captions and a ring at each tap; --keep leaves the recording and what is
#               laid over it in build/reviewvideo/attachments. Needs ffmpeg. Ask first,
#               as iosuitest.
#   uireview    The UI review (ADR 0103): the official build's screens in the system's
#               appearance, checked for quirks such as cut-off or overlapping controls,
#               with a screenshot of each in build/ui-review/index.html. Ends red on a
#               finding not in tools/uireview/allowed.txt. Followed by categories, only
#               those: settings, browser, templates, names, proposals, dialogs, git
#               or smartFiling;
#               or by one of their tests, as testNameRows, only that one; and by `all`,
#               in light and in dark. On demand only; takes the screen.
#   previewreview The UI review's walks on the preview build (ADR 0191), in
#               build/ui-review-preview/index.html, when its catalog has an add-on the
#               official build's has not; fails when those add-ons and the categories in
#               UIREVIEW_PREVIEW_CATEGORIES do not go together. Takes the screen.
#   sandboxtest The overview of proposed names from start to end on sandbox volumes made
#               afresh (PLAN.md M7). Takes the screen, as ci does.
#   benchmark   How long the add-ons take for a folder of 100 files (M7): the free
#               module in the package, Advanced File Name Patterns in treewise-modules when
#               it is beside this folder, and Suggest Names… in the app from the menu to
#               the last proposal. The package's medians fail over their targets (ADR 0073);
#               the app's, which includes the UI test's own driving, is shown without a
#               limit. The times go to build/reports/benchmarks.
#               Takes the screen, as ci does; `benchmark package` leaves out the app and
#               the screen.
#   probe       A Release build with the sandbox probe (ADR 0057): checks that the modules'
#               service holds only the App Sandbox entitlement and is denied reading a file
#               and a folder outside its container and opening a connection. Starts the app
#               without a window, so it leaves the screen alone; the build is removed after.
#   fixture     Fill build/fixtures/large with 10,000 files and a few folders, for
#               the list's performance: tools/build.sh run -TreewiseRoot "$PWD/build/fixtures/large"
#   sandbox     Attach the two sandbox volumes, Treewise Sandbox HD and T7: disk
#               images in build/sandbox/ with the prototype's demo tree, made when
#               missing (ADR 0019). `sandbox reset` makes them afresh, `sandbox
#               eject` detaches them. Try file operations with tools/build.sh run sandbox.
#               Projects/Treewise on the HD is a git repository with an item in each
#               state, to try git status by hand (ADR 0149).
#   icon        Render the app icons from tools/icon/treewise-icon.svg into the
#               AppIcon sets of both apps.
#   downloads   How often each release was downloaded from GitHub, per file: the .dmg
#               by hand from the download page, the .zip by Sparkle's updates and Homebrew.
#               The owner's own downloads count too. Uses the gh login.
#   clean       Remove build/.
#
# Commands run in the order given. The script stops at the first failure and
# exits non-zero, so it can gate commits and CI. Output goes to build/logs/,
# build/reports/ and build/DerivedData/; nothing is written loose in build/.

set -euo pipefail

# macOS ships bash 3.2; this script needs bash 4.4+ (mapfile, empty arrays under set -u).
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
  for candidate in /opt/homebrew/bin/bash /usr/local/bin/bash; do
    [[ -x "$candidate" ]] && exec "$candidate" "$0" "$@"
  done
  echo "bash 4.4 or newer is required. Run tools/setup.sh (installs it via Homebrew)." >&2
  exit 1
fi

# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SWIFT_DIRS=(Packages Apps UITests)
# Warnings fail the package build here, not in Package.swift: Xcode adds
# -suppress-warnings to package dependencies, which clashes with -warnings-as-errors.
SWIFT_TEST_FLAGS=(-Xswiftc -warnings-as-errors)
DERIVED_DATA="$BUILD_DIR/DerivedData"
# The id of the module only the probe build has (Apps/TreewiseModuleHost/SandboxProbeModule.swift).
PROBE_MODULE_ID="me.m-domain.treewise.sandbox-probe"
# The private modules and the workspace of an official build (ADR 0057).
MODULES_DIR="${TREEWISE_MODULES_DIR:-$ROOT_DIR/../treewise-modules}"
OFFICIAL_WORKSPACE="$MODULES_DIR/Treewise.xcworkspace"
OFFICIAL_DERIVED_DATA="$BUILD_DIR/DerivedData-official"
PREVIEW_WORKSPACE="$MODULES_DIR/Preview.xcworkspace"
PREVIEW_DERIVED_DATA="$BUILD_DIR/DerivedData-preview"
LOG_DIR="$BUILD_DIR/logs"
REPORT_DIR="$BUILD_DIR/reports"
EXPORT_OPTIONS="$TOOLS_DIR/ExportOptions-mac.plist"
MAC_DESTINATION="platform=macOS,arch=$(uname -m)"
COMMANDS=" check format test crossvolume benchmark probe coverage build apptest iostest iosuitest iosreview run package export appstorescreenshots appstoreartwork duo fixture sandbox icon publish screenshots demovideos reviewvideo sandboxtest uireview previewreview official run-official preview run-preview downloads quick verify ci all clean help "
# The UI tests that make the download page's screenshots, not run by apptest (ADR 0041).
SCREENSHOT_TESTS="TreewiseMacUITests/ScreenshotTests"
BENCHMARK_TESTS="TreewiseMacUITests/BenchmarkTests"
# The UI tests that play the demo videos' scenes, not run by apptest (ADR 0158).
DEMOVIDEO_TESTS="TreewiseMacUITests/DemoVideoTests"
DEMOVIDEO_DIR="$BUILD_DIR/demovideos"
# The scheme of the demo videos, which keeps the screen recording of a test that passes.
DEMOVIDEO_SCHEME="TreewiseMacDemoVideos"
# The tour video for App Review (ADR 0179), under a scheme that keeps the recording.
REVIEWVIDEO_TESTS="TreewiseiOSUITests/ReviewVideoTests"
REVIEWVIDEO_DIR="$BUILD_DIR/reviewvideo"
REVIEWVIDEO_SCHEME="TreewiseiOSDemoVideos"
SANDBOX_TESTS="TreewiseMacUITests/SandboxVolumeTests"
# The UI review's walk, on the official build only, not run by apptest (ADR 0103).
UIREVIEW_TESTS="TreewiseMacUITests/UIReviewTests"
UIREVIEW_DIR="$BUILD_DIR/ui-review"
UIREVIEW_CATEGORIES=" settings browser templates names proposals dialogs git smartFiling "
# The categories whose walks run on the preview build, for the add-ons it has and an
# official build has not; ci runs them while there are such add-ons (ADR 0191).
UIREVIEW_PREVIEW_CATEGORIES=""
UIREVIEW_PREVIEW_DIR="$BUILD_DIR/ui-review-preview"
# The tests of a category beside its own walk, test<Category>.
uireview_more_tests() {
  case "$1" in
    settings) echo testRecognitionLanguages testTestVersions ;;
    browser) echo testFileMenu testSearch testAddressBar testGoToFolder testFolderChooser ;;
    names) echo testNameRows testKeptSpelling testLargeFolder ;;
    templates) echo testTemplatePatterns ;;
  esac
}
# The input source the Mac's UI runs type with: XCUITest loses characters in some others,
# as every lowercase c in U.S. International - PC (ADR 0167).
UI_INPUT_SOURCE="com.apple.keylayout.ABC"
# The iPad's UI review (ADR 0115).
IPAD_REVIEW_TESTS="TreewiseiOSUITests/IPadReviewTests"
# The iPhone's UI tests, which run on the iPhone only (ADR 0132).
IPHONE_TESTS="TreewiseiOSUITests/IPhoneTests"
# The iPhone Duo's UI tests, which run on the Duo only (ADR 0133).
DUO_TESTS="TreewiseiOSUITests/DuoTests"
# The iPhone's UI review (ADR 0115, 0132).
IPHONE_REVIEW_TESTS="TreewiseiOSUITests/IPhoneReviewTests"
APPSTORE_SCREENSHOT_TESTS="TreewiseiOSUITests/AppStoreScreenshotTests"
APPSTORE_SCREENSHOT_DIR="$BUILD_DIR/appstore/screenshots"
APPSTORE_ARTWORK_DIR="$BUILD_DIR/appstore/artwork"
IPAD_REVIEW_DIR="$BUILD_DIR/ui-review-ipad"
IPAD_REVIEW_SCREENS=" start browser names settings templates folders following search goToFolder "
SCREENSHOT_DIR="$BUILD_DIR/screenshots"
# Where the releases are published (tools/publish.sh).
RELEASES_REPOSITORY="mag243/treewise"
declare -a SUMMARY=()

usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

require_package() {
  [[ -f "$PACKAGE_DIR/Package.swift" ]] \
    || fail "No Packages/TreewiseKit/Package.swift."
}

require_project() {
  [[ -d "$XCODE_PROJECT" ]] \
    || fail "No Treewise.xcodeproj."
}

swift_format() {
  local exe
  exe="$(xcrun --find swift-format 2>/dev/null)" || fail "swift-format not found. Run tools/setup.sh."
  "$exe" "$@"
}

# Prints the existing directories from SWIFT_DIRS that hold Swift files, relative to ROOT_DIR.
swift_dirs() {
  local d
  for d in "${SWIFT_DIRS[@]}"; do
    [[ -d "$ROOT_DIR/$d" ]] && [[ -n "$(find "$ROOT_DIR/$d" -name '*.swift' -print -quit)" ]] && echo "$d"
  done
  return 0
}

timed() {
  local name="$1"; shift
  local start=$SECONDS
  "$@"
  SUMMARY+=("$(printf '%-12s %4ds' "$name" $((SECONDS - start)))")
}

# Runs xcodebuild on the project with the shared DerivedData, logging to build/logs/[1].log.
xcode() {
  local log="$1"; shift
  xcodebuild_logged "$log" -project "$XCODE_PROJECT" -derivedDataPath "$DERIVED_DATA" "$@"
}

# Runs xcodebuild with the arguments after [1], logging to build/logs/[1].log.
# Output is shown through xcbeautify when it is installed.
# Post: fails the build with the log's tail when xcodebuild fails.
xcodebuild_logged() {
  local log="$LOG_DIR/$1.log"; shift
  mkdir -p "$LOG_DIR"
  local rc=0
  if has xcbeautify; then
    (cd "$ROOT_DIR" && xcodebuild "$@" 2>&1) | tee "$log" | xcbeautify --quiet || rc=${PIPESTATUS[0]}
  else
    (cd "$ROOT_DIR" && xcodebuild "$@" >"$log" 2>&1) || rc=$?
  fi
  ((rc == 0)) || { tail -n 30 "$log" >&2; fail "xcodebuild failed; log: ${log#"$ROOT_DIR"/}"; }
}

# Prints a fresh result bundle path under build/reports/ for [1]; xcodebuild refuses an existing one.
result_bundle() {
  local path="$REPORT_DIR/$1.xcresult"
  mkdir -p "$REPORT_DIR"
  rm -rf "$path"
  echo "$path"
}

cmd_format() {
  step "Format"
  local dirs; mapfile -t dirs < <(swift_dirs)
  ((${#dirs[@]} > 0)) || { info "No Swift files yet"; return; }
  has swiftlint || fail "swiftlint not found. Run tools/setup.sh."
  (cd "$ROOT_DIR" && swiftlint lint --fix --quiet)
  (cd "$ROOT_DIR" && swift_format format --in-place --recursive --parallel "${dirs[@]}")
  ok "Formatted"
}

cmd_check() {
  step "Check"
  local dirs; mapfile -t dirs < <(swift_dirs)
  if ((${#dirs[@]} > 0)); then
    (cd "$ROOT_DIR" && swift_format lint --strict --recursive --parallel "${dirs[@]}") \
      || fail "swift-format reported problems. Run: tools/build.sh format"
    ok "swift-format"
    has swiftlint || fail "swiftlint not found. Run tools/setup.sh."
    (cd "$ROOT_DIR" && swiftlint lint --strict --quiet) \
      || fail "SwiftLint reported problems (.swiftlint.yml, ADR 0009)"
    ok "SwiftLint"
  else
    info "No Swift files yet; swift-format and SwiftLint skipped"
  fi
  "$TOOLS_DIR/check_dependencies.sh" || fail "Dependency rules violated (ADR 0001)"
  ok "Dependency rules"
  has shellcheck || fail "shellcheck not found. Run tools/setup.sh."
  shellcheck -x "$TOOLS_DIR"/*.sh "$TOOLS_DIR"/xcode/*.sh "$TOOLS_DIR"/git-hooks/* || fail "shellcheck reported problems"
  ok "shellcheck"
}

# Runs the package tests; an optional filter narrows them to matching suites or tests.
cmd_test() {
  local filter="${1:-}"
  step "Package tests${filter:+ ($filter)}"
  require_package
  mkdir -p "$LOG_DIR"
  local args=(test --package-path "$PACKAGE_DIR" "${SWIFT_TEST_FLAGS[@]}")
  [[ -n "$filter" ]] && args+=(--filter "$filter")
  local rc=0 log="$LOG_DIR/test.log"
  swift "${args[@]}" >"$log" 2>&1 || rc=$?
  if ((rc != 0)); then
    grep -E "✘|error:" "$log" | head -n 40 >&2 || tail -n 40 "$log" >&2
    fail "Package tests failed; log: build/logs/test.log"
  fi
  # One summary line per test bundle; the full output stays in the log.
  grep -E "^✔ Test run with" "$log" | sed "s/^✔ /    /" || true
  ok "Package tests passed"
}

# Line-coverage target per package module, in percent (PLAN.md §9.1).
declare -A COVERAGE_TARGETS=([TreewiseCore]=90 [TreewiseFileSystem]=75 [TreewiseUI]=70)

# Prints the line coverage, in percent, of the package sources of module [1],
# from the last coverage run; "100.00" for a module without executable lines.
line_coverage() {
  local debug="$PACKAGE_DIR/.build/debug" binaries=() bundle
  for bundle in "$debug"/*.xctest; do
    binaries+=("$bundle/Contents/MacOS/$(basename "$bundle" .xctest)")
  done
  ((${#binaries[@]} > 0)) || return 0
  local others=() binary
  for binary in "${binaries[@]:1}"; do others+=(-object "$binary"); done
  # llvm-cov records file names relative to the package; columns 8 and 9 are
  # the line count and the missed lines.
  (cd "$PACKAGE_DIR" && xcrun llvm-cov report -instr-profile "$debug/codecov/default.profdata" \
    "${binaries[0]}" "${others[@]}") |
    awk -v prefix="Sources/$1/" 'index($1, prefix) == 1 { lines += $8; missed += $9 }
      END { printf "%.2f\n", lines ? 100 * (lines - missed) / lines : 100 }'
}

cmd_coverage() {
  step "Coverage"
  require_package
  mkdir -p "$LOG_DIR"
  local rc=0
  swift test --package-path "$PACKAGE_DIR" "${SWIFT_TEST_FLAGS[@]}" --enable-code-coverage \
    >"$LOG_DIR/coverage.log" 2>&1 || rc=$?
  ((rc == 0)) || { tail -n 30 "$LOG_DIR/coverage.log" >&2; fail "Package tests failed; log: build/logs/coverage.log"; }
  local module percent below=0
  for module in "${!COVERAGE_TARGETS[@]}"; do
    percent="$(line_coverage "$module")"
    [[ -n "$percent" ]] || fail "No coverage data for $module"
    if awk -v p="$percent" -v t="${COVERAGE_TARGETS[$module]}" 'BEGIN { exit !(p >= t) }'; then
      ok "$module $percent % (target ${COVERAGE_TARGETS[$module]} %)"
    else
      warn "$module $percent % is below its target of ${COVERAGE_TARGETS[$module]} %"
      below=1
    fi
  done
  ((below == 0)) || fail "Coverage below target"
}

# The cross-volume suites run only when TREEWISE_CROSS_VOLUME=1, so a plain test run
# never needs a disk image or hdiutil.
cmd_crossvolume() {
  step "Cross-volume tests"
  require_package
  mkdir -p "$LOG_DIR"
  local rc=0
  TREEWISE_CROSS_VOLUME=1 swift test --package-path "$PACKAGE_DIR" "${SWIFT_TEST_FLAGS[@]}" --filter CrossVolume 2>&1 |
    tee "$LOG_DIR/crossvolume.log" || rc=${PIPESTATUS[0]}
  ((rc == 0)) || fail "Cross-volume tests failed; log: build/logs/crossvolume.log"
  ok "Cross-volume tests passed"
}

# How long the add-ons take for a folder of 100 files (M7, speed targets). The package
# benchmarks run only with TREEWISE_BENCHMARK=1 and leave their times as attachments; the
# app's are XCTest metrics in the result bundle. It reports times and sets no limit.
# Builds Release with the sandbox probe (ADR 0057): the modules' service must carry only
# the App Sandbox entitlement, and a module in it must be denied reading a file and a
# folder outside its container and opening a connection, near and far. The probe module
# exists only in this build, which has its own DerivedData and is removed after.
# Starts the app without a window, so it leaves the screen alone.
cmd_probe() {
  step "Probe of the modules' service"
  require_project
  require_signing
  local derived="$BUILD_DIR/probe" rc=0
  rm -rf "$derived"
  # shellcheck disable=SC2016 # $(inherited) is for xcodebuild to expand.
  xcodebuild_logged probe -project "$XCODE_PROJECT" -derivedDataPath "$derived" \
    -scheme "$MAC_SCHEME" -configuration Release -destination "generic/platform=macOS" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) TREEWISE_PROBE' build
  local app="$derived/Build/Products/Release/$APP_NAME.app"
  [[ -d "$app" ]] || fail "No $APP_NAME.app in ${derived#"$ROOT_DIR"/}"
  "$ROOT_DIR/tools/check_module_service.sh" "$app"
  # The check of a release looks for this id; it must be findable where the probe is.
  grep -q "$PROBE_MODULE_ID" "$app/Contents/XPCServices/TreewiseModuleHost.xpc/Contents/MacOS/TreewiseModuleHost" \
    || fail "The probe build's service does not name $PROBE_MODULE_ID"
  local secret; secret="$(mktemp "${TMPDIR:-/tmp}/treewise-probe.XXXXXX")"
  echo "The modules' service must not read this." >"$secret"
  "$app/Contents/MacOS/$APP_NAME" -TreewiseProbe "$secret" >"$LOG_DIR/probe-run.log" 2>&1 || rc=$?
  rm -f "$secret"
  rm -rf "$derived"
  local line
  while IFS= read -r line; do [[ "$line" == denied* || "$line" == FAILED* ]] && info "$line"; done \
    <"$LOG_DIR/probe-run.log"
  ((rc == 0)) || fail "The modules' service was not denied everything; log: build/logs/probe-run.log"
  ok "The modules' service is denied the file, the folder and the network"
}

cmd_benchmark() {
  local only="${1:-}"
  step "Benchmarks${only:+ ($only)}"
  require_project
  [[ -z "$only" || "$only" == package ]] || fail "benchmark takes nothing or package"
  local out="$REPORT_DIR/benchmarks" rc=0 package
  rm -rf "$out"
  mkdir -p "$out" "$LOG_DIR"
  TREEWISE_BENCHMARK=1 swift test --package-path "$PACKAGE_DIR" "${SWIFT_TEST_FLAGS[@]}" \
    --filter Benchmarks --attachments-path "$out" >"$LOG_DIR/benchmark.log" 2>&1 || rc=$?
  ((rc == 0)) || fail "Package benchmarks failed; log: build/logs/benchmark.log"
  package="$MODULES_DIR/Packages/TreewiseFileNamePatternsAdvancedModule"
  if [[ -d "$package" ]]; then
    (cd "$package" && TREEWISE_BENCHMARK=1 swift test --scratch-path "$BUILD_DIR/official/benchmark" \
      "${SWIFT_TEST_FLAGS[@]}" --filter Benchmarks --attachments-path "$out" \
      >"$LOG_DIR/benchmark-advanced.log" 2>&1) \
      || fail "Advanced File Name Patterns's benchmarks failed; log: build/logs/benchmark-advanced.log"
  fi
  local file
  for file in "$out"/*.txt; do [[ -f "$file" ]] && info "$(cat "$file")"; done
  if [[ "$only" == package ]]; then
    ok "Times in ${out#"$ROOT_DIR"/}"
    return
  fi
  local bundle="$REPORT_DIR/Benchmarks.xcresult"
  rm -rf "$bundle"
  xcode benchmark -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" \
    -resultBundlePath "$bundle" -only-testing:"$BENCHMARK_TESTS" test
  xcrun xcresulttool get test-results metrics --path "$bundle" >"$out/app-metrics.json"
  # Suggest Names… for 100 files, from the menu to the last proposal. The time includes
  # the UI test's own driving, so it sets no limit (ADR 0073).
  python3 - "$out/app-metrics.json" <<'PY'
import json, statistics, sys
for test in json.load(open(sys.argv[1])):
    for run in test.get("testRuns", []):
        for metric in run.get("metrics", []):
            values = metric.get("measurements", [])
            if values:
                median = statistics.median(values)
                print(f"    {test['testIdentifier']}: {metric['displayName']} "
                      f"median {median:.3f} {metric.get('unitOfMeasurement', '')} "
                      f"of {len(values)}")
PY
  ok "Times in ${out#"$ROOT_DIR"/}"
}

cmd_build() {
  step "Build"
  require_project
  # build-for-testing also compiles the UI tests, without taking the screen (ADR 0028).
  xcode build-mac -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" build-for-testing
  ok "$MAC_SCHEME"
  xcode build-ios -scheme "$IOS_SCHEME" -destination 'generic/platform=iOS Simulator' build
  ok "$IOS_SCHEME"
}

# The input source selected before the first UI run, selected again as build.sh exits.
PREVIOUS_INPUT_SOURCE=""
INPUT_SOURCE_SELECTED=0

# Selects UI_INPUT_SOURCE for a run that types with XCUITest (ADR 0167), once; a source
# that cannot be selected leaves the run to go on with a warning.
input_source_select() {
  ((INPUT_SOURCE_SELECTED)) && return 0
  if PREVIOUS_INPUT_SOURCE="$(swift "$TOOLS_DIR/inputsource/select.swift" "$UI_INPUT_SOURCE")"; then
    INPUT_SOURCE_SELECTED=1
  else
    warn "Could not select the input source $UI_INPUT_SOURCE; typed text may lose characters (ADR 0167)"
  fi
}

# Selects the input source that was selected before input_source_select again.
input_source_restore() {
  ((INPUT_SOURCE_SELECTED)) || return 0
  INPUT_SOURCE_SELECTED=0
  [[ -n "$PREVIOUS_INPUT_SOURCE" && "$PREVIOUS_INPUT_SOURCE" != "$UI_INPUT_SOURCE" ]] || return 0
  swift "$TOOLS_DIR/inputsource/select.swift" "$PREVIOUS_INPUT_SOURCE" >/dev/null \
    || warn "Could not select the input source $PREVIOUS_INPUT_SOURCE again; choose it in the menu bar"
}

# What a run leaves changed, put back as build.sh exits, also when a step fails.
restore_on_exit() {
  screenshot_volumes_restore
  input_source_restore
}

cmd_apptest() {
  local filter="${1:-}" only=() tests=() test
  step "macOS app tests${filter:+ ($filter)}"
  require_project
  input_source_select
  local bundle; bundle="$(result_bundle "$MAC_SCHEME")"
  IFS=, read -ra tests <<<"$filter"
  for test in "${tests[@]}"; do only+=(-only-testing:"TreewiseMacUITests/$test"); done
  xcode apptest -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" -resultBundlePath "$bundle" \
    -skip-testing:"$SCREENSHOT_TESTS" -skip-testing:"$BENCHMARK_TESTS" \
    -skip-testing:"$DEMOVIDEO_TESTS" -skip-testing:"$SANDBOX_TESTS" \
    -skip-testing:"$UIREVIEW_TESTS" "${only[@]}" test
  ok "$MAC_SCHEME tests passed. Results: ${bundle#"$ROOT_DIR"/}"
  slowest_tests "$bundle"
}

# Prints the slowest tests in result bundle [1]; a report that cannot be read fails nothing.
slowest_tests() {
  xcrun xcresulttool get test-results tests --path "$1" 2>/dev/null \
    | python3 "$ROOT_DIR/tools/slowest-tests.py" || true
}

# The volume names the screenshots show instead of the sandbox's own (ADR 0041).
declare -A SCREENSHOT_VOLUME_NAMES=([HD]="Macintosh HD" [T7]="T7")
# The devices of the sandbox volumes while they carry those names.
SCREENSHOT_DEVICES=()

# A volume's property from diskutil, such as DeviceIdentifier or MountPoint.
volume_info() { diskutil info -plist "$1" | plutil -extract "$2" raw -; }

# Gives the sandbox volumes their sandbox names back.
screenshot_volumes_restore() {
  local index volumes=(HD T7)
  for index in "${!SCREENSHOT_DEVICES[@]}"; do
    diskutil rename "${SCREENSHOT_DEVICES[$index]}" "Treewise Sandbox ${volumes[$index]}" >/dev/null || true
  done
  SCREENSHOT_DEVICES=()
}

# Names the sandbox volumes as a Mac's disks (ADR 0041) and sets SCREENSHOT_MOUNTS to
# where they are; screenshot_volumes_restore gives them their names back.
SCREENSHOT_MOUNTS=()
screenshot_volumes_rename() {
  local volume
  SCREENSHOT_MOUNTS=()
  for volume in HD T7; do
    SCREENSHOT_DEVICES+=("$(volume_info "$(sandbox_mount "$volume")" DeviceIdentifier)")
    diskutil rename "${SCREENSHOT_DEVICES[-1]}" "${SCREENSHOT_VOLUME_NAMES[$volume]}" >/dev/null
    SCREENSHOT_MOUNTS+=("$(volume_info "${SCREENSHOT_DEVICES[-1]}" MountPoint)")
  done
}

# Makes the download page's screenshots on fresh sandbox volumes (ADR 0041),
# named as a Mac's disks for the time it takes.
cmd_screenshots() {
  cmd_sandbox reset
  step "Screenshots"
  require_project
  input_source_select
  screenshot_volumes_rename
  local bundle="$REPORT_DIR/Screenshots.xcresult"
  rm -rf "$bundle" "$SCREENSHOT_DIR"
  mkdir -p "$REPORT_DIR" "$SCREENSHOT_DIR"
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_TREEWISE_SANDBOX
  TEST_RUNNER_TREEWISE_SANDBOX="${SCREENSHOT_MOUNTS[0]}:${SCREENSHOT_MOUNTS[1]}"
  xcode screenshots -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" \
    -resultBundlePath "$bundle" -only-testing:"$SCREENSHOT_TESTS" test
  screenshot_volumes_restore
  local exported="$SCREENSHOT_DIR/attachments"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$exported" >/dev/null
  python3 -I "$TOOLS_DIR/screenshots/name_attachments.py" "$exported" "$SCREENSHOT_DIR"
  rm -rf "$exported"
  ok "Screenshots in ${SCREENSHOT_DIR#"$ROOT_DIR"/}"
}

# The demo videos' scenes, each played on fresh sandbox volumes (ADR 0158).
DEMOVIDEO_SCENES="testExplorerLight testExplorerDark testGitLight testGitDark testCommandsLight testCommandsDark testNamesLight testNamesDark"

# Makes the demo videos (ADR 0158): DemoVideoTests plays each scene on fresh sandbox
# volumes under a scheme that keeps XCTest's screen recording of every test, and
# tools/demovideos/cut.py cuts each scene's window out of its recording.
cmd_demovideos() {
  has ffmpeg || fail "ffmpeg not found: brew install ffmpeg (ADR 0158)."
  has img2webp || fail "img2webp not found: brew install webp (ADR 0158)."
  require_project
  step "Demo videos"
  local exported="$DEMOVIDEO_DIR/attachments" scene bundle scenes=""
  for scene in $DEMOVIDEO_SCENES; do
    [[ -z "${1:-}" || "${scene,,}" == test"${1,,}"* ]] && scenes+=" $scene"
  done
  [[ -n "$scenes" ]] || fail "demovideos takes a scene: explorer, git, commands or names."
  rm -rf "$exported"
  mkdir -p "$REPORT_DIR" "$DEMOVIDEO_DIR"
  input_source_select
  xcode demovideos-build -scheme "$DEMOVIDEO_SCHEME" -destination "$MAC_DESTINATION" \
    build-for-testing
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_TREEWISE_SANDBOX
  for scene in $scenes; do
    screenshot_volumes_restore
    cmd_sandbox reset >/dev/null
    screenshot_volumes_rename
    TEST_RUNNER_TREEWISE_SANDBOX="${SCREENSHOT_MOUNTS[0]}:${SCREENSHOT_MOUNTS[1]}"
    bundle="$REPORT_DIR/DemoVideos-$scene.xcresult"
    rm -rf "$bundle"
    xcode "demovideos-$scene" -scheme "$DEMOVIDEO_SCHEME" -destination "$MAC_DESTINATION" \
      -resultBundlePath "$bundle" -only-testing:"$DEMOVIDEO_TESTS/$scene" test-without-building
    xcrun xcresulttool export attachments --path "$bundle" \
      --output-path "$exported/$scene" >/dev/null
  done
  screenshot_volumes_restore
  python3 -I "$TOOLS_DIR/demovideos/cut.py" "$exported" "$DEMOVIDEO_DIR"
  rm -rf "$exported"
  ok "Demo videos in ${DEMOVIDEO_DIR#"$ROOT_DIR"/}"
}

# Makes the tour video for App Review (ADR 0179): ReviewVideoTests walks over the sample
# files on the review's 11-inch iPad under a scheme that keeps XCTest's screen recording,
# and tools/demovideos/cut.py cuts the walk out of it with its captions and rings.
cmd_reviewvideo() {
  has ffmpeg || fail "ffmpeg not found: brew install ffmpeg (ADR 0179)."
  require_project
  step "Tour video for App Review on $IOS_REVIEW_SIMULATOR_NAME"
  local udid; udid="$(ipad_simulator "" "$IOS_REVIEW_SIMULATOR_NAME")"
  local bundle; bundle="$(result_bundle "ReviewVideo")"
  local exported="$REVIEWVIDEO_DIR/attachments"
  rm -rf "$REVIEWVIDEO_DIR"
  mkdir -p "$REVIEWVIDEO_DIR"
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged \
    --batteryLevel 100 --wifiBars 3 --cellularMode notSupported
  # In a subshell, so the status bar is the simulator's own again when the walk fails too.
  local failed=0
  (xcode reviewvideo -scheme "$REVIEWVIDEO_SCHEME" -destination "id=$udid" \
    -resultBundlePath "$bundle" -only-testing:"$REVIEWVIDEO_TESTS" test) || failed=1
  xcrun simctl status_bar "$udid" clear
  ((failed == 0)) || fail "The walk failed; log: build/logs/reviewvideo.log"
  xcrun xcresulttool export attachments --path "$bundle" \
    --output-path "$exported/tour" >/dev/null
  python3 -I "$TOOLS_DIR/demovideos/cut.py" --tour "$exported" "$REVIEWVIDEO_DIR"
  [[ "${1:-}" == --keep ]] || rm -rf "$exported"
  ok "Tour video: ${REVIEWVIDEO_DIR#"$ROOT_DIR"/}/tour.mp4"
}

# The UI review (ADR 0103): runs UIReviewTests on the official build, then makes the report
# from what they attached; red when a finding is not in tools/uireview/allowed.txt.
# What AppKit said of the app's layout during the review: constraints that cannot all hold
# and a view of a negative size are quirks too, though AppKit recovers and no screen shows
# them (ADR 0103). Lists them by test and fails when there are any.
uireview_layout_warnings() {
  local log="$LOG_DIR/uireview.log" found
  found="$(grep -oE 'test[A-Za-z]+\] : (Conflicting constraints detected|Invalid view geometry[^.]*)' \
    "$log" | sort | uniq -c || true)"
  [[ -z "$found" ]] && return 0
  printf '    layout warnings from AppKit, in %s:\n%s\n' "${log#"$ROOT_DIR"/}" "$found" >&2
  return 1
}

cmd_uireview() {
  local word variants="" categories=() only=()
  for word in "$@"; do
    if [[ "$word" == all ]]; then
      variants=all
    elif [[ "$UIREVIEW_CATEGORIES" == *" $word "* ]]; then
      categories+=("$word")
      only+=(-only-testing:"$UIREVIEW_TESTS/test${word^}")
      local test
      for test in $(uireview_more_tests "$word"); do
        only+=(-only-testing:"$UIREVIEW_TESTS/$test")
      done
    elif [[ "$word" =~ ^test[A-Z][A-Za-z]*$ ]]; then
      categories+=("$word")
      only+=(-only-testing:"$UIREVIEW_TESTS/$word")
    else
      fail "uireview takes categories (${UIREVIEW_CATEGORIES# }), a test of one, and all."
    fi
  done
  ((${#only[@]})) || only=(-only-testing:"$UIREVIEW_TESTS")
  local of="${categories[*]}"
  step "UI review${of:+ of ${of// /, }}${variants:+ (light and dark)}"
  require_paid_module
  # An add-on of the preview build only is walked there; without its name its walk is skipped.
  local workspace="$OFFICIAL_WORKSPACE" derived="$OFFICIAL_DERIVED_DATA"
  local dir="$UIREVIEW_DIR" name=UIReview
  # Smart Filing is in beta and works with a key only, so its walk enters one, which the
  # development key signs: it unlocks Debug builds and nothing else (ADR 0197).
  local -x TEST_RUNNER_UIREVIEW_LICENCE
  TEST_RUNNER_UIREVIEW_LICENCE="$(development_licence me.m-domain.treewise.smart-filing)"
  [[ "$TEST_RUNNER_UIREVIEW_LICENCE" == TW1-* ]] || fail "No development licence could be made."
  if ((${#categories[@]})) && uireview_on_preview "${categories[@]}"; then
    workspace="$PREVIEW_WORKSPACE" derived="$PREVIEW_DERIVED_DATA"
    dir="$UIREVIEW_PREVIEW_DIR" name=UIReviewPreview
  fi
  input_source_select
  local bundle; bundle="$(result_bundle "$name")"
  rm -rf "$dir"
  mkdir -p "$dir"
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_UIREVIEW_APPEARANCES=""
  [[ "$variants" == all ]] && TEST_RUNNER_UIREVIEW_APPEARANCES="light,dark"
  xcodebuild_logged uireview -workspace "$workspace" \
    -derivedDataPath "$derived" -scheme "$MAC_SCHEME" \
    -destination "$MAC_DESTINATION" -resultBundlePath "$bundle" "${only[@]}" test
  local exported="$dir/attachments"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$exported" >/dev/null
  local rc=0
  python3 -I "$TOOLS_DIR/uireview/report.py" "$exported" "$dir" \
    "$TOOLS_DIR/uireview/allowed.txt" || rc=$?
  rm -rf "$exported"
  uireview_layout_warnings || rc=$?
  ((rc == 0)) || fail "The UI review found quirks: ${dir#"$ROOT_DIR"/}/index.html"
  ok "No quirks found: ${dir#"$ROOT_DIR"/}/index.html"
}

# Prints a licence key for the modules [1] that Debug builds take, made without the vault.
development_licence() {
  "$MODULES_DIR/tools/licence.sh" issue --development --key-id dev-1 --name "Ada Lovelace" \
    --modules "$1" | tail -n 1
}

# Whether one of the categories or tests [@] runs on the preview build.
uireview_on_preview() {
  local word category
  for word in "$@"; do
    for category in $UIREVIEW_PREVIEW_CATEGORIES; do
      [[ "$word" == "$category" || "$word" == "test${category^}" ]] && return 0
    done
  done
  return 1
}

# The UI review's walks on the preview build, while it has an add-on the official build has
# not (ADR 0191). Fails when those add-ons and the preview's categories do not go together,
# so that no walk is left out unnoticed and a released add-on's walk moves to the official review.
cmd_previewreview() {
  step "Add-ons not released yet"
  [[ -d "$PREVIEW_WORKSPACE" ]] \
    || fail "No ${PREVIEW_WORKSPACE}: the private treewise-modules folder belongs beside treewise."
  local official preview beyond categories
  official="$(official_catalog)" || fail "The official catalog could not be asked for its modules."
  preview="$(catalog_modules "$MODULES_DIR/Preview/TreewiseModuleCatalog" \
    "$BUILD_DIR/preview/TreewiseModuleCatalog")" \
    || fail "The preview's catalog could not be asked for its modules."
  beyond="$(modules_beyond "$official" "$preview")"
  read -ra categories <<<"$UIREVIEW_PREVIEW_CATEGORIES"
  if [[ -z "$beyond" ]]; then
    ((${#categories[@]} == 0)) || fail "The preview has no add-on the official build has not," \
      "yet ${categories[*]} run on it: move their walks to the official review."
    ok "The preview has no add-on the official build has not"
    return
  fi
  ((${#categories[@]})) || fail "The preview has ${beyond//$'\n'/, } beyond the official build," \
    "and no category of the UI review runs on it (UIREVIEW_PREVIEW_CATEGORIES)."
  ok "The preview has ${beyond//$'\n'/, } beyond the official build"
  cmd_uireview "${categories[@]}"
}

# Runs the overview's test from start to end on sandbox volumes made afresh.
cmd_sandboxtest() {
  cmd_sandbox reset
  step "Sandbox UI test"
  require_project
  input_source_select
  local bundle="$REPORT_DIR/SandboxTests.xcresult"
  rm -rf "$bundle"
  mkdir -p "$REPORT_DIR"
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_TREEWISE_SANDBOX
  TEST_RUNNER_TREEWISE_SANDBOX="$(sandbox_mount HD):$(sandbox_mount T7)"
  xcode sandboxtest -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" \
    -resultBundlePath "$bundle" -only-testing:"$SANDBOX_TESTS" test
  ok "The overview works on the sandbox volumes. Results: ${bundle#"$ROOT_DIR"/}"
}

cmd_iostest() {
  step "iOS app tests"
  require_project
  local udid; udid="$(ios_simulator_udid)"
  [[ -n "$udid" ]] || fail "Simulator '$IOS_SIMULATOR_NAME' not found. Run tools/setup.sh."
  local bundle; bundle="$(result_bundle "TreewiseKit-iOS")"
  local log="$LOG_DIR/iostest.log" rc=0
  mkdir -p "$LOG_DIR"
  # The package's own scheme holds its test targets; xcodebuild finds it from
  # inside the package folder.
  (cd "$PACKAGE_DIR" && xcodebuild -scheme TreewiseKit-Package -derivedDataPath "$DERIVED_DATA-ios" \
    -destination "id=$udid" -resultBundlePath "$bundle" test >"$log" 2>&1) || rc=$?
  ((rc == 0)) || { tail -n 30 "$log" >&2; fail "iOS package tests failed; log: ${log#"$ROOT_DIR"/}"; }
  ok "Package tests passed on iOS $IOS_SIMULATOR_OS. Results: ${bundle#"$ROOT_DIR"/}"
}

# The pinned iPad simulator's id, or that of the simulator named [2], booted and shown in the
# Simulator app when [1] is --show, so the owner can watch the tests (ADR 0115); otherwise
# xcodebuild runs it out of sight.
ipad_simulator() {
  local name="${2:-$IOS_SIMULATOR_NAME}"
  local udid; udid="$(ios_simulator_udid "$name")"
  [[ -n "$udid" ]] || fail "Simulator '$name' not found. Run tools/setup.sh."
  if [[ "${1:-}" == --show ]]; then
    xcrun simctl boot "$udid" 2>/dev/null || true
    open -a Simulator --args -CurrentDeviceUDID "$udid"
  fi
  echo "$udid"
}

# The name of a simulator of the review's iPad on iOS [1], made when there is none; the
# runtime must be installed (Xcode > Settings > Components).
ios_simulator_on() {
  local os="$1" name="$IOS_REVIEW_SIMULATOR_DEVICE_TYPE on iOS $1" runtime
  if [[ -z "$(ios_simulator_udid "Treewise $name")" ]]; then
    runtime="$(ios_runtime_id "$os")"
    [[ -n "$runtime" ]] || fail "No iOS $os runtime: install it from Xcode > Settings > Components."
    xcrun simctl create "Treewise $name" "$IOS_REVIEW_SIMULATOR_DEVICE_TYPE" "$runtime" >/dev/null \
      || fail "Could not create a simulator on iOS $os."
  fi
  echo "Treewise $name"
}

# The iPad app's UI tests on the pinned simulator (ADR 0114), or only those of the filter,
# as Class or Class/testName separated by commas; --show first opens the Simulator app, and
# --11inch runs them on the UI review's smaller iPad on the newest iOS, --iphone runs the
# iPhone's (IPhoneTests, ADR 0132) on the pinned iPhone, --iphone-newest on the newest iOS,
# where the search field stands at the bottom (ADR 0213), and --duo the iPhone Duo's
# (DuoTests, ADR 0133) on the pinned Duo; the iPads' runs skip both. --skip-idle skips
# XCUITest's wait for the app to come to rest on iOS 27 and later (ADR 0115).
cmd_iosuitest() {
  local show="" filter="" name="$IOS_SIMULATOR_NAME" os="$IOS_SIMULATOR_OS" only=() tests=()
  local word test other="" skip=(-skip-testing:"$IPHONE_TESTS" -skip-testing:"$DUO_TESTS")
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_TREEWISE_SKIP_IDLE=""
  for word in "$@"; do
    case "$word" in
      --show) show=--show ;;
      --skip-idle) TEST_RUNNER_TREEWISE_SKIP_IDLE=YES ;;
      --11inch) name="$IOS_REVIEW_SIMULATOR_NAME" os="$IOS_REVIEW_SIMULATOR_OS" ;;
      --iphone)
        name="$IOS_IPHONE_SIMULATOR_NAME" os="$IOS_IPHONE_SIMULATOR_OS"
        skip=() filter="${filter:-IPhoneTests}"
        ;;
      --iphone-newest)
        name="$IOS_APPSTORE_IPHONE_SIMULATOR_NAME" os="$IOS_APPSTORE_IPHONE_SIMULATOR_OS"
        skip=() filter="${filter:-IPhoneTests}"
        ;;
      --duo)
        name="$IOS_DUO_SIMULATOR_NAME" os="$IOS_DUO_SIMULATOR_OS"
        skip=() filter="${filter:-DuoTests}"
        ;;
      --ios) other=next ;;
      *)
        if [[ "$other" == next ]]; then other="$word"; else filter="$word"; fi
        ;;
    esac
  done
  if [[ -n "$other" ]]; then
    [[ "$other" != next ]] || fail "--ios takes an iOS version, such as 26.5."
    name="$(ios_simulator_on "$other")" os="$other"
  fi
  step "iPad app UI tests${filter:+ ($filter)} on $name${TEST_RUNNER_TREEWISE_SKIP_IDLE:+, without the waits for rest}"
  require_project
  local udid; udid="$(ipad_simulator "$show" "$name")"
  local bundle; bundle="$(result_bundle "TreewiseiOS-UI")"
  IFS=, read -ra tests <<<"$filter"
  for test in "${tests[@]}"; do only+=(-only-testing:"TreewiseiOSUITests/$test"); done
  xcode iosuitest -scheme "$IOS_SCHEME" -destination "id=$udid" -resultBundlePath "$bundle" \
    -skip-testing:"$IPAD_REVIEW_TESTS" -skip-testing:"$IPHONE_REVIEW_TESTS" \
    -skip-testing:"$APPSTORE_SCREENSHOT_TESTS" -skip-testing:"$REVIEWVIDEO_TESTS" \
    "${skip[@]}" \
    "${only[@]}" test
  ok "iPad app UI tests passed on iOS $os. Results: ${bundle#"$ROOT_DIR"/}"
}

# The iPad's UI review (ADR 0115): a screen, `all` for light and dark, and --show.
cmd_iosreview() {
  local word screen="" show="" only=()
  for word in "$@"; do
    case "$word" in
      all) ;;
      --show) show=--show ;;
      *)
        [[ "$IPAD_REVIEW_SCREENS" == *" $word "* ]] ||
          fail "iosreview takes a screen (${IPAD_REVIEW_SCREENS# }), all and --show."
        screen="$word"
        ;;
    esac
  done
  local -x TEST_RUNNER_UIREVIEW_APPEARANCES=""
  [[ " $* " == *" all "* ]] && TEST_RUNNER_UIREVIEW_APPEARANCES="light,dark"
  step "iPad and iPhone UI review${screen:+ of $screen}${TEST_RUNNER_UIREVIEW_APPEARANCES:+ (light and dark)}"
  require_project
  rm -rf "$IPAD_REVIEW_DIR"
  mkdir -p "$IPAD_REVIEW_DIR"
  local exported="$IPAD_REVIEW_DIR/attachments"
  # The pinned iPad, a smaller one on the newest iOS whose screens are named "11inch", and
  # the iPhone's, named "iphone" (ADR 0132): built once, then walked on all at the same time,
  # each into its own log and results.
  xcode iosreview-build -scheme "$IOS_SCHEME" -destination "generic/platform=iOS Simulator" \
    build-for-testing
  local -x TEST_RUNNER_UIREVIEW_DEVICE
  local device name udid bundle pids=() failed=0 pid
  local walk
  for device in "" 11inch iphone; do
    name="$IOS_SIMULATOR_NAME" walk="$IPAD_REVIEW_TESTS"
    [[ "$device" == 11inch ]] && name="$IOS_REVIEW_SIMULATOR_NAME"
    [[ "$device" == iphone ]] && name="$IOS_IPHONE_SIMULATOR_NAME" walk="$IPHONE_REVIEW_TESTS"
    only=(-only-testing:"$walk${screen:+/test${screen^}}")
    udid="$(ipad_simulator "$show" "$name")"
    bundle="$(result_bundle "IPadReview${device:+-$device}")"
    info "On $name"
    (
      TEST_RUNNER_UIREVIEW_DEVICE="$device"
      xcode "iosreview${device:+-$device}" -scheme "$IOS_SCHEME" -destination "id=$udid" \
        -resultBundlePath "$bundle" "${only[@]}" test-without-building
    ) &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
  if ((failed != 0)); then
    # The next run writes over the results and logs, so a failed walk's are set aside: its
    # screenshot at the failure is what tells why a step that passes on a rerun failed.
    local kept="$REPORT_DIR/failed-iosreview"
    rm -rf "$kept"
    mkdir -p "$kept"
    cp -R "$REPORT_DIR"/IPadReview*.xcresult "$LOG_DIR"/iosreview*.log "$kept"/
    fail "The iPad UI review's walk failed; results and logs kept in ${kept#"$ROOT_DIR"/}"
  fi
  for device in "" 11inch iphone; do
    xcrun xcresulttool export attachments \
      --path "$REPORT_DIR/IPadReview${device:+-$device}.xcresult" \
      --output-path "$exported/${device:-pinned}" >/dev/null
  done
  local rc=0
  python3 -I "$TOOLS_DIR/uireview/report.py" "$exported" "$IPAD_REVIEW_DIR" \
    "$TOOLS_DIR/uireview/allowed-ipad.txt" || rc=$?
  rm -rf "$exported"
  ((rc == 0)) || fail "The iPad UI review found quirks: ${IPAD_REVIEW_DIR#"$ROOT_DIR"/}/index.html"
  # A dark run that looked at the light screens passes too: found here.
  if [[ -n "$TEST_RUNNER_UIREVIEW_APPEARANCES" ]]; then
    python3 -I "$TOOLS_DIR/uireview/dark.py" "$IPAD_REVIEW_DIR" ||
      fail "The dark run showed light screens: ${IPAD_REVIEW_DIR#"$ROOT_DIR"/}/index.html"
  fi
  # A step the app never came to rest for passes, a minute late: found here instead.
  python3 -I "$TOOLS_DIR/uireview/idle.py" "$TOOLS_DIR/uireview/allowed-ipad.txt" \
    "$LOG_DIR"/iosreview.log "$LOG_DIR"/iosreview-11inch.log "$LOG_DIR"/iosreview-iphone.log ||
    fail "The app did not come to rest at the steps above; logs: build/logs/iosreview*.log"
  ok "No quirks found: ${IPAD_REVIEW_DIR#"$ROOT_DIR"/}/index.html"
}

# The App Store's screenshots (ADR 0118, 0145): AppStoreScreenshotTests in each language of
# the listing with the status bar's time fixed, copied to
# build/appstore/screenshots/<device>/<locale>/ for tools/appstore/upload.py. The 13-inch
# iPad's; with --iphone the iPhone's, on the iPhone 16 Pro, both on the newest iOS as the
# Duo (ADR 0150); with --duo the iPhone Duo's, its
# outer display with the Duo folded shut and its inner one with it open, as duoctl folds it.
# --show opens Simulator.
cmd_appstorescreenshots() {
  local show="" device=ipad word
  APPSTORE_APPEARANCE=light
  for word in "$@"; do
    case "$word" in
      --show) show=--show ;;
      --iphone) device=iphone ;;
      --duo) device=duo ;;
      --dark) APPSTORE_APPEARANCE=dark ;;
      *) fail "appstorescreenshots takes --iphone, --duo, --dark and --show." ;;
    esac
  done
  step "App Store screenshots ($device, $APPSTORE_APPEARANCE)"
  require_project
  local udid
  case "$device" in
    ipad) appstore_walk "$(ipad_simulator "$show" "$IOS_APPSTORE_IPAD_SIMULATOR_NAME")" ipad ;;
    iphone)
      appstore_walk "$(ipad_simulator "$show" "$IOS_APPSTORE_IPHONE_SIMULATOR_NAME")" iphone
      ;;
    duo)
      has duoctl || fail "duoctl missing. Run tools/setup.sh."
      udid="$(ipad_simulator "$show" "$IOS_DUO_SIMULATOR_NAME")"
      xcrun simctl boot "$udid" 2>/dev/null || true
      duoctl -d "$udid" close >/dev/null
      appstore_walk "$udid" duo-outer
      duoctl -d "$udid" open >/dev/null
      appstore_walk "$udid" duo-inner
      duoctl -d "$udid" close >/dev/null
      ;;
  esac
}

# The App Store's artwork (ADR 0174): the header and the search result in each language of
# the listing, composed from the tree's drawing and the first dark screenshot of the iPad
# and of the iPhone, in build/appstore/artwork/<locale>/, which it replaces.
cmd_appstoreartwork() {
  step "App Store artwork"
  local shots="$APPSTORE_SCREENSHOT_DIR-dark"
  [[ -d "$shots/ipad" ]] || fail "No dark iPad screenshots. Run: tools/build.sh appstorescreenshots --dark"
  [[ -d "$shots/iphone" ]] \
    || fail "No dark iPhone screenshots. Run: tools/build.sh appstorescreenshots --iphone --dark"
  rm -rf "$APPSTORE_ARTWORK_DIR"
  swift "$TOOLS_DIR/appstore/artwork/render.swift" "$TOOLS_DIR/appstore/artwork/tree.svg" \
    "$shots" "$APPSTORE_ARTWORK_DIR" || fail "Could not compose the artwork"
  ok "Artwork: ${APPSTORE_ARTWORK_DIR#"$ROOT_DIR"/}/"
}

# The walk of the device [2] (ipad, iphone, duo-outer or duo-inner) on the simulator [1],
# its screenshots in build/appstore/screenshots/[2]/, which it replaces; the dark ones in
# build/appstore/screenshots-dark/[2]/, so the set the uploader sends stays the light one.
appstore_walk() {
  local udid="$1" device="$2"
  local bundle; bundle="$(result_bundle "AppStoreScreenshots-$device")"
  local output="$APPSTORE_SCREENSHOT_DIR"
  [[ "$APPSTORE_APPEARANCE" == dark ]] && output="$APPSTORE_SCREENSHOT_DIR-dark"
  local folder="$output/$device"
  rm -rf "$folder"
  mkdir -p "$folder"
  xcrun simctl boot "$udid" 2>/dev/null || true
  # An iPhone shows its carrier's bars, which an iPad without cellular does not have.
  local cellular=(--cellularMode notSupported)
  [[ "$device" == ipad ]] || cellular=(--cellularMode active --cellularBars 4 --operatorName "")
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiBars 3 "${cellular[@]}"
  # xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
  local -x TEST_RUNNER_APPSTORE_DEVICE="$device"
  local -x TEST_RUNNER_APPSTORE_APPEARANCE="$APPSTORE_APPEARANCE"
  xcode "appstorescreenshots-$device" -scheme "$IOS_SCHEME" -destination "id=$udid" \
    -resultBundlePath "$bundle" -only-testing:"$APPSTORE_SCREENSHOT_TESTS" test
  xcrun simctl status_bar "$udid" clear
  local exported="$folder/attachments"
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$exported" >/dev/null
  python3 -I "$TOOLS_DIR/appstore/collect_screenshots.py" "$exported" "$output"
  rm -rf "$exported"
  ok "Screenshots in ${folder#"$ROOT_DIR"/}"
}

# The pinned iPhone Duo simulator's id, booted.
duo_simulator() {
  local udid; udid="$(ios_simulator_udid "$IOS_DUO_SIMULATOR_NAME")"
  [[ -n "$udid" ]] || fail "Simulator '$IOS_DUO_SIMULATOR_NAME' not found. Run tools/setup.sh."
  xcrun simctl boot "$udid" 2>/dev/null || true
  echo "$udid"
}

# Hands the words after it to duoctl for the pinned iPhone Duo (ADR 0145).
cmd_duo() {
  has duoctl || fail "duoctl missing. Run tools/setup.sh."
  local udid; udid="$(duo_simulator)"
  duoctl -d "$udid" "$@"
}

# Builds the macOS app (Debug) and starts it in the foreground with the arguments given.
cmd_run() {
  step "Run"
  require_project
  xcode build-mac -scheme "$MAC_SCHEME" -destination "$MAC_DESTINATION" build
  launch_app "$DERIVED_DATA" "$@"
}

# Runs the official build (ADR 0057), as cmd_run runs the open one.
cmd_run_official() {
  step "Run the official build"
  build_official
  launch_app "$OFFICIAL_DERIVED_DATA" "$@"
}

# Builds the official app with the add-ons that are not released yet.
cmd_preview() {
  step "Preview build"
  [[ -d "$PREVIEW_WORKSPACE" ]] \
    || fail "No ${PREVIEW_WORKSPACE}: the private treewise-modules folder belongs beside treewise."
  xcodebuild_logged build-preview -workspace "$PREVIEW_WORKSPACE" \
    -derivedDataPath "$PREVIEW_DERIVED_DATA" -scheme "$MAC_SCHEME" \
    -destination "$MAC_DESTINATION" build
  ok "$MAC_SCHEME, with the add-ons that are not released yet"
}

# Runs the preview build, as cmd_run runs the open one.
cmd_run_preview() {
  cmd_preview
  launch_app "$PREVIEW_DERIVED_DATA" "$@"
}

# Starts the Debug app built in the DerivedData [1], with the words after it as its
# arguments; `sandbox` first confines it to the sandbox volumes, attached first.
launch_app() {
  local derived="$1"; shift
  local app
  app="$(find "$derived/Build/Products/Debug" -maxdepth 1 -name "$APP_NAME.app" -print -quit 2>/dev/null)"
  [[ -n "$app" ]] || fail "No $APP_NAME.app in ${derived#"$ROOT_DIR"/}/Build/Products/Debug"
  local exe; exe="$app/Contents/MacOS/$(defaults read "$app/Contents/Info" CFBundleExecutable)"
  if [[ "${1:-}" == sandbox ]]; then
    shift
    cmd_sandbox attach
    set -- -TreewiseSandbox "$(sandbox_mount HD):$(sandbox_mount T7)" "$@"
  fi
  info "Starting ${app#"$ROOT_DIR"/}"
  "$exe" "$@"
}

# Archives the macOS app in Release to build/archives/; prints the archive path.
# A release is the official build (ADR 0087): archived from the workspace in
# treewise-modules, after its catalog has said it holds a paid module.
archive_mac() {
  local archive="$BUILD_DIR/archives/$MAC_SCHEME.xcarchive"
  rm -rf "$archive"
  require_paid_module >&2
  xcodebuild_logged archive -workspace "$OFFICIAL_WORKSPACE" -derivedDataPath "$OFFICIAL_DERIVED_DATA" \
    -scheme "$MAC_SCHEME" -configuration Release -destination "generic/platform=macOS" \
    -archivePath "$archive" TREEWISE_TEST_VERSION="${TREEWISE_TEST_VERSION:-}" archive >&2
  echo "$archive"
}

# The certificate that signs a release, and the notary keychain profile (ADR 0030).
SIGNING_CERTIFICATE="Developer ID Application"
NOTARY_PROFILE="${TREEWISE_NOTARY_PROFILE:-treewise-notary}"

require_signing() {
  [[ -f "$EXPORT_OPTIONS" ]] || fail "No tools/ExportOptions-mac.plist"
  grep -q "\"$SIGNING_CERTIFICATE: " <<<"$(security find-identity -v -p codesigning)" \
    || fail "No \"$SIGNING_CERTIFICATE\" certificate in the keychain; signing a release needs one."
}

# Archives the app and exports it signed with the Developer ID into $1.
export_mac() {
  local out="$1"
  rm -rf "$out"
  local archive; archive="$(archive_mac)"
  mkdir -p "$LOG_DIR"
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out" \
    -exportOptionsPlist "$EXPORT_OPTIONS" >"$LOG_DIR/export.log" 2>&1 \
    || { tail -n 30 "$LOG_DIR/export.log" >&2; fail "Export failed; log: build/logs/export.log"; }
}

# The notarytool arguments for the API key: from the environment in CI, else
# from the keychain profile.
notary_credentials() {
  if [[ -n "${NOTARY_KEY_PATH:-}" ]]; then
    printf '%s\n' --key "$NOTARY_KEY_PATH" --key-id "${NOTARY_KEY_ID:?}" --issuer "${NOTARY_ISSUER_ID:?}"
  else
    printf '%s\n' --keychain-profile "$NOTARY_PROFILE"
  fi
}

# Sends a zip or disk image to Apple's notary service and waits for its
# verdict; a rejection prints the service's log.
notarize_file() {
  local file="$1"
  local name; name="$(basename "$file")"
  local result="$LOG_DIR/notarize-$name.json"
  local credentials; mapfile -t credentials < <(notary_credentials)
  info "Waiting for Apple's notary service ($name)"
  xcrun notarytool submit "$file" "${credentials[@]}" --wait --output-format json >"$result" \
    || { cat "$result" >&2; fail "Could not submit $name for notarization; see the output above."; }
  local status id
  status="$(plutil -extract status raw "$result")"
  id="$(plutil -extract id raw "$result")"
  if [[ "$status" != Accepted ]]; then
    xcrun notarytool log "$id" "${credentials[@]}" "$LOG_DIR/notarize-$name-log.json" >/dev/null 2>&1 || true
    fail "Notarization of $name: $status; log: build/logs/notarize-$name-log.json"
  fi
  ok "Notarized $name ($id)"
}

# Staples the notary's ticket to an app or a disk image, so it opens offline too.
staple() {
  xcrun stapler staple "$1" >"$LOG_DIR/staple.log" 2>&1 \
    || fail "Could not staple the ticket to $(basename "$1"); log: build/logs/staple.log"
}

# Notarizes the app, which the service takes as a zip, and staples it.
notarize_app() {
  local app="$1"
  local upload="$BUILD_DIR/release/$APP_NAME-notarize.zip"
  ditto -c -k --keepParent "$app" "$upload"
  notarize_file "$upload"
  rm -f "$upload"
  staple "$app"
}

# Builds the disk image people install from (ADR 0034): the stapled app and a
# link to Applications on the rendered background, signed with the Developer ID.
make_disk_image() {
  local app="$1" out="$2"
  local work="$BUILD_DIR/dmg"
  rm -rf "$work"
  mkdir -p "$work"
  ensure_dmgbuild
  local scale
  for scale in 1 2; do
    swift "$TOOLS_DIR/dmg/render.swift" "$TOOLS_DIR/dmg/background.svg" "$work/background@${scale}x.png" "$scale" \
      || fail "Could not render the disk image background"
  done
  tiffutil -cathidpicheck "$work/background@1x.png" "$work/background@2x.png" -out "$work/background.tiff" \
    >/dev/null 2>&1 || fail "Could not combine the background images"
  "$DMGBUILD" -s "$TOOLS_DIR/dmg/settings.py" -D app="$app" -D background="$work/background.tiff" \
    "$APP_NAME" "$out" >"$LOG_DIR/dmgbuild.log" 2>&1 \
    || fail "dmgbuild failed; log: build/logs/dmgbuild.log"
  codesign --sign "$SIGNING_CERTIFICATE" --timestamp "$out" 2>"$LOG_DIR/codesign-dmg.log" \
    || fail "Could not sign the disk image; log: build/logs/codesign-dmg.log"
}

# Fails unless the app's signature holds and Gatekeeper lets it open.
verify_release() {
  local app="$1"
  codesign --verify --deep --strict "$app" 2>"$LOG_DIR/codesign.log" \
    || fail "The signature does not verify; log: build/logs/codesign.log"
  spctl --assess --type exec "$app" 2>"$LOG_DIR/spctl.log" \
    || fail "Gatekeeper rejects the app; log: build/logs/spctl.log"
  ok "Gatekeeper accepts $APP_NAME.app"
  "$ROOT_DIR/tools/check_module_service.sh" "$app"
  ! grep -q "$PROBE_MODULE_ID" "$app/Contents/XPCServices/TreewiseModuleHost.xpc/Contents/MacOS/TreewiseModuleHost" \
    || fail "The modules' service holds the sandbox probe; only tools/build.sh probe builds it"
  ok "The modules' service holds no sandbox probe"
}

# Fails unless Gatekeeper lets the disk image open.
verify_disk_image() {
  spctl --assess --type open --context context:primary-signature "$1" 2>"$LOG_DIR/spctl-dmg.log" \
    || fail "Gatekeeper rejects the disk image; log: build/logs/spctl-dmg.log"
  ok "Gatekeeper accepts $(basename "$1")"
}

# Exports, notarizes and checks the app, then zips it as
# build/release/Treewise-<version>-<build>.zip for Sparkle and Homebrew, and
# makes, notarizes and checks the .dmg beside it for people (ADR 0034).
cmd_package() {
  step "Package"
  require_project
  require_signing
  local exported="$BUILD_DIR/$MAC_SCHEME"
  local app="$exported/$APP_NAME.app"
  rm -rf "$BUILD_DIR/release"
  mkdir -p "$BUILD_DIR/release"
  export_mac "$exported"
  [[ -d "$app" ]] || fail "No $APP_NAME.app in ${exported#"$ROOT_DIR"/}"
  notarize_app "$app"
  verify_release "$app"
  local version build
  version="$(defaults read "$app/Contents/Info" CFBundleShortVersionString)"
  build="$(defaults read "$app/Contents/Info" CFBundleVersion)"
  local base="$BUILD_DIR/release/$APP_NAME-$version-$build"
  ditto -c -k --keepParent "$app" "$base.zip"
  make_disk_image "$app" "$base.dmg"
  notarize_file "$base.dmg"
  staple "$base.dmg"
  verify_disk_image "$base.dmg"
  ok "$APP_NAME $version ($build) -> ${base#"$ROOT_DIR"/}.zip and .dmg"
}

# Publishes the tagged HEAD from this Mac (ADR 0035): what is published is exactly the
# tagged source, with its changelog notes. `beta` publishes a test version for those who
# receive them; a release is built from the same code as its newest test version, unless
# --without-beta says it is a pressing fault's repair (ADR 0201).
cmd_publish() {
  local kind=release word
  for word in "$@"; do
    case "$word" in
      beta) kind=beta ;;
      --without-beta) kind=release-without-beta ;;
      *) fail "publish takes beta or --without-beta, not $word." ;;
    esac
  done
  step "Publish checks"
  require_project
  local version tag remote_tag number=""
  version="$(grep -o 'MARKETING_VERSION = [^;]*' "$XCODE_PROJECT/project.pbxproj" | sort -u | sed 's/MARKETING_VERSION = //')"
  tag="$("$TOOLS_DIR/release_source.sh" "$kind" "$version" "$ROOT_DIR" "$MODULES_DIR")"
  remote_tag="$(git -C "$ROOT_DIR" ls-remote origin "refs/tags/$tag" "refs/tags/$tag^{}" | tail -n 1 | cut -f 1)"
  [[ "$remote_tag" == "$(git -C "$ROOT_DIR" rev-parse HEAD)" ]] \
    || fail "The tag $tag is not at HEAD on GitHub; push it first: git push origin $tag"
  "$TOOLS_DIR/release_notes.sh" "$version" >/dev/null
  ok "$APP_NAME $version, tag $tag at HEAD"
  [[ "$kind" == beta ]] && number="${tag##*-beta.}"
  # The build stamps it into the app, for About (tools/xcode/stamp_build_timestamp.sh).
  local -x TREEWISE_TEST_VERSION="$number"
  cmd_package
  local stamped
  stamped="$(plutil -extract TreewiseTestVersion raw "$BUILD_DIR/$MAC_SCHEME/$APP_NAME.app/Contents/Info.plist" 2>/dev/null || true)"
  [[ "$stamped" == "$number" ]] || fail "The app says it is test version '$stamped', not '$number'."
  "$TOOLS_DIR/publish.sh" "$tag"
  if [[ "$kind" == beta ]]; then
    # On this Mac only: which add-ons were tested, for the release's check.
    git -C "$MODULES_DIR" tag "$tag"
    ok "Add-ons tagged $tag"
  fi
}

cmd_export() {
  step "Export"
  require_project
  require_signing
  export_mac "$BUILD_DIR/$MAC_SCHEME"
  ok "$MAC_SCHEME -> build/$MAC_SCHEME"
}

# Number of files and folders in the large fixture.
ICON_SOURCE="$ROOT_DIR/tools/icon/treewise-icon.svg"
ICON_MAC="$ROOT_DIR/Apps/TreewiseMac/Resources/Assets.xcassets/AppIcon.appiconset"
ICON_IOS="$ROOT_DIR/Apps/TreewiseiOS/Resources/Assets.xcassets/AppIcon.appiconset"
ICON_MAC_PIXELS=(16 32 64 128 256 512 1024)
ICON_IOS_PIXELS=1024

# Renders the app icons from the SVG: the macOS sizes with the plate as drawn,
# the iOS icon full bleed, which iOS rounds itself. The file names are the ones
# the sets' Contents.json list.
cmd_icon() {
  step "Icon"
  local pixels
  for pixels in "${ICON_MAC_PIXELS[@]}"; do
    swift "$ROOT_DIR/tools/icon/render.swift" "$ICON_SOURCE" "$ICON_MAC/icon_$pixels.png" "$pixels" \
      || fail "Could not render the ${pixels}px macOS icon"
  done
  swift "$ROOT_DIR/tools/icon/render.swift" "$ICON_SOURCE" "$ICON_IOS/icon_$ICON_IOS_PIXELS.png" \
    "$ICON_IOS_PIXELS" --full-bleed || fail "Could not render the iOS icon"
  ok "Rendered ${#ICON_MAC_PIXELS[@]} macOS sizes and the iOS icon"
}

FIXTURE_FILES=10000
FIXTURE_FOLDERS=12

# Fills build/fixtures/large with files of a few kinds and some folders, for
# checking that a folder with 10,000 files scrolls smoothly (M2).
cmd_fixture() {
  step "Fixture"
  local dir="$BUILD_DIR/fixtures/large" i
  rm -rf "$dir"
  mkdir -p "$dir"
  for ((i = 1; i <= FIXTURE_FOLDERS; i++)); do mkdir "$dir/Folder $i"; done
  local names=("IMG_%d.heic" "Report %d.pdf" "notes-%d.md" "Clip %d.mov" "data_%d.csv")
  for ((i = 1; i <= FIXTURE_FILES; i++)); do
    # shellcheck disable=SC2059 # the names are the format strings
    printf "%d" "$i" >"$dir/$(printf "${names[i % ${#names[@]}]}" "$i")"
  done
  ok "$FIXTURE_FILES files and $FIXTURE_FOLDERS folders in ${dir#"$ROOT_DIR"/}"
}

SANDBOX_DIR="$BUILD_DIR/sandbox"
SANDBOX_TREE="$ROOT_DIR/tools/sandbox/demo-tree.tsv"
SANDBOX_SIZE="8g"

# The mount point of a sandbox volume (HD or T7).
sandbox_mount() { printf "/Volumes/Treewise Sandbox %s" "$1"; }

sandbox_image() { printf "%s/%s.sparseimage" "$SANDBOX_DIR" "$1"; }

sandbox_attached() { grep -qF "$(sandbox_image "$1")" <<<"$(hdiutil info)"; }

# The disks of every attached sandbox image, also of an image replaced since
# it was attached, which keeps its path in `hdiutil info`.
sandbox_disks() {
  hdiutil info | awk -v dir="$SANDBOX_DIR/" '
    /^image-path/ { mine = index($0, dir) > 0 }
    mine && /^\/dev\/disk[0-9]+[[:space:]]/ { print $1; mine = 0 }'
}

# Attaches a volume's image and checks it got the volume's own name: with
# that name taken, macOS mounts it as "… 1" and the seed would fill the other.
sandbox_attach() {
  local mounted
  # Without -quiet, hdiutil also warns that attach is deprecated; only that line is dropped.
  mounted="$(hdiutil attach "$(sandbox_image "$1")" 2> >(grep -v "is deprecated" >&2) | awk -F '\t' '/\/Volumes\// { sub(/[[:space:]]+$/, "", $NF); print $NF }')"
  [[ "$mounted" == "$(sandbox_mount "$1")" ]] || {
    hdiutil detach "$mounted" -quiet || true
    fail "Another volume is called $(sandbox_mount "$1"); eject it, then try again"
  }
}

# Fills a folder with `count` clips of `size` MiB each: one written, the rest
# APFS clones of it, so seeding stays fast while a copy to another volume
# still moves every byte and takes long enough to show progress.
# A text file at `$1` of about `$2` KiB: numbered lines, so git reads it as text and
# a history shows its lines, where a file of zeros would be binary.
sandbox_text_file() {
  awk -v name="${1##*/}" -v bytes="$(( ${2%k} * 1024 ))" 'BEGIN {
    for (i = 1; total < bytes; i++) {
      line = sprintf("Treewise sandbox: line %d of %s\n", i, name)
      printf "%s", line
      total += length(line)
    }
  }' >"$1"
}

# A demo picture at `$1`: a landscape drawn by make_image.py, as PNG, JPEG
# or HEIC after the name's extension.
sandbox_image_file() {
  local target="$1" png
  png="$(mktemp -t treewise-image).png"
  python3 -I "$TOOLS_DIR/sandbox/make_image.py" "${target##*/}" "$png"
  case "${target##*.}" in
    png) cp "$png" "$target" ;;
    heic) sips -s format heic "$png" --out "$target" >/dev/null ;;
    *) sips -s format jpeg "$png" --out "$target" >/dev/null ;;
  esac
  rm -f "$png"
}

sandbox_clips() {
  local folder="$1" size="$2" count="$3" stamp="${4//[-: ]/}" index
  mkdir -p "$folder"
  dd if=/dev/zero of="$folder/Clip_0001.mov" bs=1m count="$size" status=none
  for ((index = 2; index <= count; index++)); do
    cp -c "$folder/Clip_0001.mov" "$folder/$(printf 'Clip_%04d.mov' "$index")"
  done
  touch -t "$stamp" "$folder"/*.mov
}

# Fills new sandbox volumes with the demo tree, then gives everything its date.
sandbox_seed() {
  local path kind modified size count target
  while IFS=$'\t' read -r path kind modified size count; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    target="$(sandbox_mount "${path%%/*}")/${path#*/}"
    case "$kind" in
      folder) mkdir -p "$target" ;;
      clips) sandbox_clips "$target" "$size" "$count" "$modified" ;;
      hidden) mkdir -p "$target"; chflags hidden "$target" ;;
      app) mkdir -p "$target/Contents"; printf "APPL????" >"$target/Contents/PkgInfo" ;;
      image) sandbox_image_file "$target" ;;
      text) sandbox_text_file "$target" "$size" ;;
      file)
        if [[ "$size" == *k ]]; then
          dd if=/dev/zero of="$target" bs=1k count="${size%k}" status=none
        elif [[ -n "$size" ]]; then
          dd if=/dev/zero of="$target" bs=1m count="$size" status=none
        else
          printf "Treewise sandbox: %s\n" "${target##*/}" >"$target"
        fi ;;
      *) fail "Unknown kind '$kind' in ${SANDBOX_TREE#"$ROOT_DIR"/}" ;;
    esac
  done <"$SANDBOX_TREE"
  while IFS=$'\t' read -r path kind modified _; do
    [[ -z "$path" || "$path" == \#* ]] && continue
    touch -t "${modified//[-: ]/}" "$(sandbox_mount "${path%%/*}")/${path#*/}"
  done <"$SANDBOX_TREE"
  sandbox_git
}

# Makes Projects/Treewise on the HD volume a git repository with an item in each state, for
# trying git status by hand (ADR 0149): one commit ahead of its upstream, a bare repository
# on the same volume, and one behind; a merge left in conflict; in the top folder and in
# Sources a changed and a new item; two ignored items. Nothing outside the sandbox volumes
# is touched.
sandbox_git() {
  local work origin
  work="$(sandbox_mount HD)/Users/Home/Projects/Treewise"
  origin="$(sandbox_mount HD)/Users/Shared/treewise-origin.git"
  # Apart from the owner's own git settings, such as signing commits.
  sandbox_git_in() {
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
      git -C "$work" -c user.name=Sandbox -c user.email=sandbox@example.com "$@"
  }
  printf '*.log\nbuild/\n' >"$work/.gitignore"
  # A README with a history as a project's, for the file history in the demo video.
  cat >"$work/README.md" <<'README'
# Treewise

A file manager with a folder tree, tabs and two folders side by side.
README
  sandbox_git_in init -q -b main
  sandbox_git_in add -A
  sandbox_git_in commit -q -m "First version"
  cat >>"$work/README.md" <<'README'

## Installing

Download the disk image and drag Treewise to Applications.
README
  sandbox_git_in commit -q -am "Describe how to install"
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init -q --bare -b main "$origin"
  sandbox_git_in remote add origin "$origin"
  sandbox_git_in push -q -u origin main
  # A commit the upstream has and the branch lacks, then one the other way round.
  sandbox_git_in commit -q --allow-empty -m "Bump the version to 1.1"
  sandbox_git_in push -q
  sandbox_git_in reset -q --hard HEAD~1
  cat >>"$work/README.md" <<'README'

## Keyboard shortcuts

- ⌘X and ⌘V move the selection to another folder.
- ⌥⌘N opens a second window beside this one.
README
  sandbox_git_in commit -q -am "List the keyboard shortcuts"
  # A merge that leaves a file in conflict.
  sandbox_git_in switch -q -c feature
  printf "// Hidden files show when the setting is on.\n" >>"$work/Sources/FileTreeView.swift"
  sandbox_git_in commit -q -am "Show hidden files in the tree"
  sandbox_git_in switch -q main
  printf "// Folders sort before files.\n" >>"$work/Sources/FileTreeView.swift"
  sandbox_git_in commit -q -am "Sort folders before files"
  sandbox_git_in merge -q feature >/dev/null 2>&1 || true
  # Changes in the working copy: changed, new and ignored.
  printf "// The window opens on the last folder shown.\n" >>"$work/Sources/TreewiseApp.swift"
  printf "// A search field for the folder shown.\n" >"$work/Sources/SearchField.swift"
  # The top folder too holds one of each, for the download page's screenshot.
  printf -- "- ⌘T opens a new tab.\n" >>"$work/README.md"
  printf "# Changelog\n\n## 1.0\n\nThe first version.\n" >"$work/CHANGELOG.md"
  printf "Treewise sandbox: a log\n" >"$work/debug.log"
  mkdir -p "$work/build"
  printf "Treewise sandbox: built\n" >"$work/build/Treewise.o"
}

# Attaches the sandbox volumes, making and filling them first when missing;
# `reset` makes them afresh, `eject` detaches them (ADR 0019).
cmd_sandbox() {
  local action="${1:-attach}" volume disk created=0
  step "Sandbox ($action)"
  if [[ "$action" == eject || "$action" == reset ]]; then
    for disk in $(sandbox_disks); do
      hdiutil detach "$disk" -quiet \
        || fail "Could not detach $disk; quit Treewise and close Finder windows on the sandbox"
    done
    [[ "$action" == eject ]] && { ok "Detached the sandbox volumes"; return; }
    rm -rf "$SANDBOX_DIR"
  fi
  mkdir -p "$SANDBOX_DIR"
  for volume in HD T7; do
    if [[ ! -f "$(sandbox_image "$volume")" ]]; then
      hdiutil create -quiet -size "$SANDBOX_SIZE" -type SPARSE -fs APFS \
        -volname "Treewise Sandbox $volume" "$(sandbox_image "$volume")"
      created=1
    fi
    sandbox_attached "$volume" || sandbox_attach "$volume"
  done
  ((created)) && sandbox_seed
  ok "Attached $(sandbox_mount HD) and $(sandbox_mount T7)"
}

# Builds the macOS app from the private workspace, with its own DerivedData (ADR 0057).
build_official() {
  [[ -d "$OFFICIAL_WORKSPACE" ]] \
    || fail "No ${OFFICIAL_WORKSPACE}: the private treewise-modules folder belongs beside treewise."
  xcodebuild_logged build-official -workspace "$OFFICIAL_WORKSPACE" \
    -derivedDataPath "$OFFICIAL_DERIVED_DATA" -scheme "$MAC_SCHEME" \
    -destination "$MAC_DESTINATION" build
  ok "$MAC_SCHEME, from the workspace"
}

# The official build (ADR 0057): the app from the private workspace, the private
# packages' tests, and the catalog asked whether it lists a paid module.
cmd_official() {
  step "Official build"
  require_paid_module
  build_official
  local package name log
  for package in "$MODULES_DIR"/Packages/*/; do
    [[ -d "$package/Tests" ]] || continue
    name="$(basename "$package")"
    log="$LOG_DIR/official-$name.log"
    (cd "$package" && swift test --scratch-path "$BUILD_DIR/official/$name" \
      "${SWIFT_TEST_FLAGS[@]}" >"$log" 2>&1) \
      || { tail -n 30 "$log" >&2; fail "$name's tests failed; log: ${log#"$ROOT_DIR"/}"; }
    ok "$name's tests"
  done
}

# Fails unless the catalog of the official build lists a paid module, by asking the
# catalog, not by searching a binary (ADR 0057, ADR 0087): a release or official build
# without its paid add-on stops here.
require_paid_module() {
  [[ -d "$OFFICIAL_WORKSPACE" ]] \
    || fail "No ${OFFICIAL_WORKSPACE}: the private treewise-modules folder belongs beside treewise."
  local catalog
  catalog="$(official_catalog)" || fail "The catalog could not be asked for its modules."
  grep -q " paid$" <<<"$catalog" || fail "The catalog lists no paid module: $catalog"
  ok "The catalog lists $(grep -c . <<<"$catalog") modules, a paid one among them"
}

# Prints the modules the catalog package in folder [1] lists, one `<id> free|paid` a line,
# built in the scratch folder [2]: the official and the preview catalog have the same name,
# so each needs its own.
catalog_modules() {
  (cd "$1" && swift run --quiet --disable-sandbox --scratch-path "$2" treewise-catalog)
}

# The modules the official build's catalog lists.
official_catalog() {
  catalog_modules "$MODULES_DIR/Packages/TreewiseModuleCatalog" \
    "$BUILD_DIR/official/TreewiseModuleCatalog"
}

# Prints the ids of the modules that the catalog listing [2] has and the listing [1] has not.
modules_beyond() {
  comm -13 <(cut -d' ' -f1 <<<"$1" | sort) <(cut -d' ' -f1 <<<"$2" | sort)
}

cmd_downloads() {
  step "Downloads of $RELEASES_REPOSITORY"
  command -v gh >/dev/null || fail "gh is missing; run tools/setup.sh"
  local releases
  releases="$(gh api --paginate "repos/$RELEASES_REPOSITORY/releases?per_page=100")" \
    || fail "GitHub did not answer; is gh logged in (gh auth status)?"
  python3 -I -c '
import json, sys
releases = json.loads(sys.argv[1])
row = "    %-10s%6s%6s  %s"
total = {"dmg": 0, "zip": 0}
print(row % ("Version", "dmg", "zip", "Published"))
for release in releases:
    counts = {"dmg": 0, "zip": 0}
    for asset in release["assets"]:
        kind = asset["name"].rsplit(".", 1)[-1]
        if kind in counts:
            counts[kind] += asset["download_count"]
            total[kind] += asset["download_count"]
    date = (release.get("published_at") or "")[:10]
    print(row % (release["tag_name"], counts["dmg"], counts["zip"], date))
print((row % ("Total", total["dmg"], total["zip"], "")).rstrip())
' "$releases"
  info "dmg: downloaded by hand; zip: mostly Sparkle updates and Homebrew."
}

cmd_clean() {
  step "Clean"
  if [[ -d "$SANDBOX_DIR" ]]; then cmd_sandbox eject; fi
  rm -rf "${BUILD_DIR:?}"
  ok "Removed build/"
}

run_command() {
  case "$1" in
    check) timed check cmd_check ;;
    format) timed format cmd_format ;;
    test) timed test cmd_test "${2:-}" ;;
    crossvolume) timed crossvolume cmd_crossvolume ;;
    benchmark) timed benchmark cmd_benchmark "${2:-}" ;;
    probe) timed probe cmd_probe ;;
    coverage) timed coverage cmd_coverage ;;
    build) timed build cmd_build ;;
    apptest) timed apptest cmd_apptest "${2:-}" ;;
    iostest) timed iostest cmd_iostest ;;
    iosuitest) timed iosuitest cmd_iosuitest "${@:2}" ;;
    iosreview) timed iosreview cmd_iosreview "${@:2}" ;;
    appstorescreenshots) timed appstorescreenshots cmd_appstorescreenshots "${@:2}" ;;
    package) timed package cmd_package ;;
    export) timed export cmd_export ;;
    publish) timed publish cmd_publish "${@:2}" ;;
    screenshots) timed screenshots cmd_screenshots ;;
    demovideos) timed demovideos cmd_demovideos "${@:2}" ;;
    reviewvideo) timed reviewvideo cmd_reviewvideo "${@:2}" ;;
    uireview) timed uireview cmd_uireview "${@:2}" ;;
    sandboxtest) timed sandboxtest cmd_sandboxtest ;;
    fixture) timed fixture cmd_fixture ;;
    duo) cmd_duo "${@:2}" ;;
    sandbox) timed sandbox cmd_sandbox "${2:-}" ;;
    icon) timed icon cmd_icon ;;
    appstoreartwork) timed appstoreartwork cmd_appstoreartwork ;;
    clean) timed clean cmd_clean ;;
    downloads) timed downloads cmd_downloads ;;
    official) timed official cmd_official ;;
    previewreview) timed previewreview cmd_previewreview ;;
    preview) timed preview cmd_preview ;;
    quick) run_command check; run_command test ;;
    verify) run_command check; run_command test; run_command build ;;
    ci)
      run_command verify; run_command official; run_command apptest
      run_command uireview; run_command previewreview; run_command iosreview
      run_command iosuitest; run_command iosuitest --iphone
      ;;
    all) run_command ci; run_command export ;;
    -h|--help|help) usage; exit 0 ;;
    *) usage; fail "Unknown command: $1" ;;
  esac
}

trap restore_on_exit EXIT
(($# == 0)) && set -- ci
while (($#)); do
  c="$1"; shift
  if [[ "$c" == run ]]; then
    cmd_run "$@"
    exit 0
  elif [[ "$c" == duo ]]; then
    # duo hands every word after it to duoctl.
    cmd_duo "$@"
    exit 0
  elif [[ "$c" == run-official ]]; then
    cmd_run_official "$@"
    exit
  elif [[ "$c" == run-preview ]]; then
    cmd_run_preview "$@"
    exit 0
  elif [[ ( "$c" == test || "$c" == apptest ) && -n "${1:-}" && "$COMMANDS" != *" $1 "* ]]; then
    # test and apptest take an optional filter as their next word, unless that
    # word is a command.
    run_command "$c" "$1"; shift
  elif [[ "$c" == iosuitest ]]; then
    # iosuitest takes --show, --skip-idle, --11inch, --iphone, --duo, --ios and a filter as its
    # next words, a word that is no command.
    words=()
    while (($#)) && [[ "$1" == --show || "$COMMANDS" != *" $1 "* ]]; do
      words+=("$1"); shift
    done
    run_command "$c" "${words[@]}"
  elif [[ "$c" == appstorescreenshots ]]; then
    # appstorescreenshots takes --iphone, --duo, --dark and --show as its next words.
    words=()
    while (($#)) && [[ "$1" == --iphone || "$1" == --duo || "$1" == --dark || "$1" == --show ]]; do
      words+=("$1"); shift
    done
    run_command "$c" "${words[@]}"
  elif [[ "$c" == iosreview ]]; then
    # iosreview takes a screen, `all` and --show as its next words.
    words=()
    while (($#)) && [[ "$1" == all || "$1" == --show || "$IPAD_REVIEW_SCREENS" == *" $1 "* ]]; do
      words+=("$1"); shift
    done
    run_command "$c" "${words[@]}"
  elif [[ "$c" == uireview ]]; then
    # uireview takes a category, a test of one and `all` as its next words.
    words=()
    while (($#)) && [[ "$1" == all || "$UIREVIEW_CATEGORIES" == *" $1 "* \
      || "$1" =~ ^test[A-Z][A-Za-z]*$ ]]; do
      words+=("$1"); shift
    done
    run_command "$c" "${words[@]}"
  elif [[ "$c" == demovideos && " explorer git commands names " == *" ${1:-} "* && -n "${1:-}" ]]; then
    run_command "$c" "$1"; shift
  elif [[ "$c" == publish && ( "${1:-}" == beta || "${1:-}" == --without-beta ) ]]; then
    run_command "$c" "$1"; shift
  elif [[ "$c" == reviewvideo && "${1:-}" == --keep ]]; then
    run_command "$c" "$1"; shift
  elif [[ "$c" == benchmark && "${1:-}" == package ]]; then
    run_command "$c" "$1"; shift
  elif [[ "$c" == sandbox && ( "${1:-}" == reset || "${1:-}" == eject ) ]]; then
    run_command "$c" "$1"; shift
  else
    run_command "$c"
  fi
done

step "Summary"
for line in "${SUMMARY[@]}"; do info "$line"; done
ok "Build succeeded"
