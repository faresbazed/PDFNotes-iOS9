#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
bash tests/run_library_listing.sh
bash tests/run_library_backup.sh
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/LibraryFavoritesTests.m src/LibraryFavorites.m src/LibraryListing.m -o build/tests/library-favorites-tests $(gnustep-config --base-libs)
build/tests/library-favorites-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/AnnotationFilesTests.m src/AnnotationFiles.m -o build/tests/annotation-tests $(gnustep-config --base-libs)
build/tests/annotation-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/LibraryNamesTests.m src/LibraryNames.m -o build/tests/library-name-tests $(gnustep-config --base-libs)
build/tests/library-name-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/LibraryFilesTests.m src/LibraryFiles.m src/AnnotationFiles.m -o build/tests/library-file-tests $(gnustep-config --base-libs)
build/tests/library-file-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/ReaderNavigationTests.m src/ReaderNavigation.m -o build/tests/reader-navigation-tests $(gnustep-config --base-libs)
build/tests/reader-navigation-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/PDFToUnicodeTests.m src/PDFToUnicode.m -o build/tests/pdf-to-unicode-tests $(gnustep-config --base-libs)
build/tests/pdf-to-unicode-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/UpdateReleaseTests.m src/UpdateRelease.m -o build/tests/update-release-tests $(gnustep-config --base-libs)
build/tests/update-release-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/PDFDesignTokensTests.m src/PDFDesignTokens.m -o build/tests/design-token-tests $(gnustep-config --base-libs) -lm
build/tests/design-token-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/PDFTextSearchTests.m src/PDFTextSearch.m -o build/tests/pdf-text-search-tests $(gnustep-config --base-libs)
build/tests/pdf-text-search-tests
clang $(gnustep-config --objc-flags) -I"$(gcc -print-file-name=include)" -Isrc \
    tests/InkPresetsTests.m src/InkPresets.m -o build/tests/ink-presets-tests $(gnustep-config --base-libs) -lm
build/tests/ink-presets-tests
