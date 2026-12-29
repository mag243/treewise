#!/usr/bin/env bash
# Verifies the import rules of ADR 0001 that Package.swift cannot express:
#   - TreewiseCore imports only Foundation (no UI frameworks, no other module).
#   - TreewiseFileSystem imports no UI framework and not TreewiseUI.
#   - TreewiseModuleInterface imports only Foundation and TreewiseCore, and names
#     no way to reach a file, so a module receives data only (ADR 0057).
#   - TreewiseModuleXPC, the module catalog and the modules' service reach no file
#     system or UI code, and the service's entitlements are the App Sandbox alone.
#   - the macOS app reaches a file on disk through diskURL or diskPath (ADR 0076),
#     and uses no SwiftUI (ADR 0082);
#   - removeItem( appears only in TreewiseFileSystem's FileOperationRunner, the
#     one place that removes a user's file without the Trash (ADR 0004, 0018),
#     and for folders Treewise made itself (ADR 0020, 0074), such as the iPad app's
#     fixture for a UI test, in a Debug build's temporary directory (ADR 0114), and
#     for what Smart Filing keeps of a folder, in Treewise's own folder (ADR 0187), and
#     for the copies of Treewise's settings and what they replace (ADR 0201);
#   - TreewiseCore's and TreewiseUI's texts are looked up in their own catalog (ADR 0017).
# Package.swift already enforces the dependency direction between the modules.
set -euo pipefail
# shellcheck source=tools/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SOURCES="$PACKAGE_DIR/Sources"
UI_FRAMEWORKS='AppKit|UIKit|SwiftUI|Cocoa'

# Prints "file:line: import" for every import in the Swift files under [1].
imports_in() {
  [[ -d "$1" ]] || return 0
  grep -rnE --include='*.swift' '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]' "$1" || true
}

# Prints the imports under [1] whose module matches the regex [2], relative to ROOT_DIR.
violations() {
  imports_in "$1" | grep -E "import[[:space:]]+(class |struct |enum |protocol |func |var )?($2)([.[:space:]]|$)" |
    sed "s|^$ROOT_DIR/||" || true
}

found=0
report() {
  local rule="$1" lines="$2"
  [[ -n "$lines" ]] || return 0
  printf '%s:\n%s\n' "$rule" "$lines" >&2
  found=1
}

if [[ ! -d "$SOURCES" ]]; then
  info "No Packages/TreewiseKit/Sources yet; dependency check skipped"
  exit 0
fi

core_non_foundation="$(imports_in "$SOURCES/TreewiseCore" |
  grep -vE 'import[[:space:]]+Foundation([.[:space:]]|$)' | sed "s|^$ROOT_DIR/||" || true)"
report "TreewiseCore may import only Foundation" "$core_non_foundation"
report "TreewiseFileSystem may not import a UI framework or TreewiseUI" \
  "$(violations "$SOURCES/TreewiseFileSystem" "$UI_FRAMEWORKS|TreewiseUI")"

interface_imports="$(imports_in "$SOURCES/TreewiseModuleInterface" |
  grep -vE 'import[[:space:]]+(Foundation|TreewiseCore)([.[:space:]]|$)' | sed "s|^$ROOT_DIR/||" || true)"
report "TreewiseModuleInterface may import only Foundation and TreewiseCore" "$interface_imports"
report "TreewiseModuleInterface may not name a way to reach a file" \
  "$(grep -rnE --include='*.swift' '\b(URL|FileManager|FileHandle|FileItem)\b' \
    "$SOURCES/TreewiseModuleInterface" 2>/dev/null | sed "s|^$ROOT_DIR/||" || true)"

# Prints the imports under [1] other than the modules named by the regex [2].
imports_besides() {
  imports_in "$1" | grep -vE "import[[:space:]]+($2)([.[:space:]]|\$)" | sed "s|^$ROOT_DIR/||" || true
}

report "TreewiseModuleXPC may import only Foundation, Synchronization, os, TreewiseCore and TreewiseModuleInterface" \
  "$(imports_besides "$SOURCES/TreewiseModuleXPC" 'Foundation|Synchronization|os|TreewiseCore|TreewiseModuleInterface')"
report "TreewiseFileNamePatternsModule may import only Foundation, TreewiseCore and TreewiseModuleInterface" \
  "$(imports_besides "$SOURCES/TreewiseFileNamePatternsModule" 'Foundation|TreewiseCore|TreewiseModuleInterface')"
report "The module catalog may import only TreewiseModuleInterface and TreewiseFileNamePatternsModule" \
  "$(imports_besides "$ROOT_DIR/Packages/TreewiseModuleCatalog/Sources" 'TreewiseModuleInterface|TreewiseFileNamePatternsModule')"
# TreewiseCore and TreewiseModuleInterface are for the probe build's module (tools/build.sh probe).
report "The modules' service may import only Foundation, TreewiseCore, the interface, the catalog and TreewiseModuleXPC" \
  "$(imports_besides "$ROOT_DIR/Apps/TreewiseModuleHost" 'Foundation|TreewiseCore|TreewiseModuleInterface|TreewiseModuleCatalog|TreewiseModuleXPC')"

service_entitlements="$ROOT_DIR/Apps/TreewiseModuleHost.entitlements"
if [[ "$(grep -c '<key>' "$service_entitlements" || true)" != "1" ]] \
  || ! grep -q '<key>com.apple.security.app-sandbox</key>' "$service_entitlements"; then
  report "The modules' service may hold only the App Sandbox entitlement" "$service_entitlements"
fi

removals="$(grep -rn --include='*.swift' 'removeItem(' "$SOURCES" "$ROOT_DIR/Apps" 2>/dev/null |
  grep -v "$SOURCES/TreewiseFileSystem/FileOperationRunner.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/FileCopier+Removing.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/PromiseInbox.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/FolderTemplateStore.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/SmartFiling/SmartFilingStore.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/SettingsBackups.swift:" |
  grep -v "$SOURCES/TreewiseFileSystem/Archives/ArchiveWorkspace.swift:" |
  grep -v "$SOURCES/TreewiseTestSupport/" |
  grep -v "$ROOT_DIR/Apps/TreewiseiOS/TestRun.swift:" | sed "s|^$ROOT_DIR/||" || true)"
report "Only FileOperationRunner, its FileCopier, PromiseInbox, FolderTemplateStore's deleted templates, ArchiveWorkspace, SmartFilingStore's own files, SettingsBackups' copies and the iPad's TestRun may call removeItem (ADR 0004, 0020, 0074, 0114, 0187, 0201); use TrashService" \
  "$removals"

raw_paths="$(grep -rnE --include='*.swift' 'URL\(fileURLWithPath:.*rawValue|forFile:.*rawValue' "$ROOT_DIR/Apps/TreewiseMac" 2>/dev/null |
  sed "s|^$ROOT_DIR/||" || true)"
report "An item's file on disk comes from diskURL or diskPath, which are nil inside an archive (ADR 0076)" \
  "$raw_paths"

report "The macOS app uses AppKit, not SwiftUI (ADR 0082)" \
  "$(violations "$ROOT_DIR/Apps/TreewiseMac" 'SwiftUI')"

# A package's text looked up without its bundle is looked up in the app's catalog, where
# it is missing, so it shows in English. Counted per file: a file may pass the bundle on.
unbundled=""
for module in TreewiseCore TreewiseUI; do
  while IFS= read -r file; do
    lookups="$({ grep -o 'localized:' "$file" || true; } | wc -l)"
    bundles="$({ grep -o 'bundle:' "$file" || true; } | wc -l)"
    ((lookups <= bundles)) || unbundled+="${file#"$ROOT_DIR"/}: $((lookups)) lookups, $((bundles)) bundles"$'\n'
  done < <(grep -rl --include='*.swift' 'localized:' "$SOURCES/$module" 2>/dev/null || true)
done
report "A package's String(localized:) names its bundle, or its text is not translated (ADR 0017)" \
  "${unbundled%$'\n'}"

((found == 0)) || exit 1
