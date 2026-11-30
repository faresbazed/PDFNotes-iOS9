#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
d="$out/Documents"
mkdir -p "$d/Annotations" "$d/History" "$d/Empty"
printf 'root PDF\n' > "$d/Notes.pdf"
printf 'notebook PDF\n' > "$d/History/Notes.pdf"
printf '<plist><dict><key>bookmarks</key><array><integer>1</integer></array></dict></plist>\n' > "$d/Annotations/History%2FNotes.pdf.plist"
cp -R "$d" "$out/expected"
if [[ $(uname -s) == Darwin ]]; then
    flags=(-fobjc-arc -framework Foundation)
else
    mkdir "$out/objc"
    touch "$out/objc/blocks_runtime.h"
    flags=($(gnustep-config --objc-flags) -fblocks -I"$(gcc -print-file-name=include)" -I"$out" $(gnustep-config --base-libs))
    (cd "$d" && zip -qr "$out/snapshot.zip" .)
fi
clang -Isrc tests/LibraryBackupTests.m src/LibraryBackup.m "${flags[@]}" -o "$out/test"
"$out/test" "$out"
diff -r "$out/expected" "$d"
mkdir "$out/restored"
unzip -q "$out/saved.zip" -d "$out/restored"
restored="$out/restored"
if [[ -d "$restored/Documents" ]]; then restored="$restored/Documents"; fi
for item in Notes.pdf History/Notes.pdf Annotations/History%2FNotes.pdf.plist; do
    cmp "$out/expected/$item" "$restored/$item"
done
test -d "$restored/Empty"
echo 'PASS: library ZIP survives snapshot cleanup and restores PDFs, folders and sidecar'
