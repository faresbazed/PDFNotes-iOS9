# PDF Notes v4.3.1 (iPad 3 / iOS 9.3.6 Edition)

Lightweight, native Objective-C PDF reader, handwritten annotator, and notebook app engineered specifically for **iPad 3 (`armv7` 32-bit, A5X SoC, 2048×1536 Retina display, 1 GB RAM) running iOS 9.0–9.3.6**.

In the library, swipe left on a PDF or notebook and tap **Favorite**, or long-press it and choose **Add to Favorites**. Tap **Favorites** at the library root to search and sort starred documents from all folders; tap **All Items** to return. Renaming or moving a document in the app keeps its star. Duplicates start unstarred.

To star or unstar several documents at once, tap **Select**, tick the PDFs, then tap **Favorite** or **Unfavorite**. Only the stars change; no file is moved or deleted. Folders cannot be selected.

Tap **Recent** at the library root to reopen one of the last 10 PDFs you opened. **Clear Recent List** empties the list without deleting anything.

To send a PDF to another app, long-press it and choose **Share Original PDF…**. This shares the file as stored, without your ink or notes; use the reader's export for an annotated copy.

To reuse a pen or marker style, tap the active Pen or Marker button in the reader to open the style panel, then **Presets…**. **Save Current as Preset…** stores the tool, color and thickness under a name (up to 12 presets); tapping a preset switches to it. The last pen and marker settings you used are still remembered separately. Deleting a preset does not change ink already drawn.

If your ink or notes cannot be saved (for example when storage is full), the reader shows a red **Changes not saved** bar. Your changes stay in memory and PDF Notes keeps retrying on its own; tap the bar to retry at once or to export an annotated copy. The bar disappears when the save succeeds. A PDF sent from another app that cannot be added to the library stays in the Inbox folder and is tried again on the next refresh.

## Updating with 3uTools without losing your PDFs

**Back up before installing this or any other IPA.** A normal in-place update keeps Documents. If an installer deletes the app first, iOS removes its data container too; app code cannot prevent that.

On a jailbroken iPad with AppSync, use **⋯ → Check for Updates…** in the main library (**+ → Check for Updates…** in v4.2 and earlier). Install the first version that includes this button manually. PDF Notes checks GitHub and verifies the downloaded IPA before offering an in-place install. If the device closes PDF Notes during the update, tap its Home Screen icon or allow the reopen reminder and tap it when the update finishes. If the jailbreak does not authorize in-app installs, share the verified IPA and follow the manual steps below. Do not uninstall PDF Notes to resolve an installation error.

If the connection drops, times out or GitHub is briefly unavailable, the check and the download each try up to 3 times (after 2 and 4 seconds), and Cancel stops the wait. A connection that cannot be verified, a download that does not match the release, and a failed install are never retried. A package left over from an update that was interrupted is deleted at the next check, not reused.

1. **You can back up before updating, even on v4.0.** Return to the library so edits are saved. Connect and unlock the iPad, then use 3uTools’ app file sharing (or iTunes File Sharing) to open **PDF Notes → Documents**. Copy **all its contents** to a new folder on your PC, including nested folders and `Annotations`. The PDFs alone do not contain your editable handwriting, notes or bookmarks.
2. **Check the copy before installing.** Compare the folder contents and file sizes, open a few PDFs on the PC, and check that the annotation files are present if you marked up documents. Keep this copy until you have checked the updated library.
3. **Update over the installed app.** Use the same app identity (`com.pdfnotes.ios9`) and compatible signing. If 3uTools offers only uninstall/reinstall, asks to delete data, or reports a signing conflict, cancel rather than removing your only copy.
4. **If the library is empty**, first turn off Favorites and clear any search. Check Documents over USB. If the files are gone, close PDF Notes and copy the backed-up **contents** into its new Documents folder, not into `Documents/Documents`. Preserve names, subfolders and `Annotations`. If anything is already there, copy it to the PC separately first and resolve conflicts rather than replacing newer work. Reopen PDF Notes and check a marked-up PDF.

**On v4.0.1 or later**, you can also choose **Library → ⋯ → Back Up Library… → Share Library ZIP…** (under **+** in v4.2 and earlier). Save the ZIP to a trusted destination outside PDF Notes, then open it on your computer and check it as above. For recovery, extract it and follow step 4. The ZIP and USB methods cover Documents, not preferences such as Favorites or every reading position.

**Already lost the library?** Keep any older backups untouched. Check for a previous Documents export, a computer/device backup from before the update that includes PDF Notes data, or original PDFs in mail or cloud storage. Originals alone won’t recover app annotations. Without a surviving copy, PDF Notes cannot recover a deleted container.

For future update releases, use a numeric tag matching the IPA's short version (for example, `v4.2`), and attach the build output as `PDFNotes.ipa` with GitHub's SHA-256 asset digest. Keep the existing app bundle identifier.

For iOS 9 TLS compatibility, the updater supplements the system roots for GitHub's release hosts only: [Sectigo E46/R46](https://www.sectigo.com/knowledge-base/detail/Sectigo-Public-Intermediates-and-Roots) for `api.github.com` and `github.com`, and [ISRG Root X1](https://letsencrypt.org/certificates/) for `release-assets.githubusercontent.com`. It still checks the server's certificate chain and hostname.

## Reader navigation

- Tap **Continue Reading** at the library root to reopen the last PDF you read at its saved page.
- In **Reader Options**, turn on **Keep Screen Awake** to prevent auto-lock while reading. The library still uses the normal auto-lock setting.
- Tap the document with two fingers to undo the last annotation edit.
- Tap the page counter, then **Saved**. Choose **All**, **Bookmarks**, or **Annotated**. A page with both a bookmark and a note or drawing appears in both filters, but only once in All.
- After jumping from the page browser, Go to Page, or a search result, open **Reader Options → Jump Back to Page …**. You can retrace up to 16 jumps in the current document. Scrolling, reopening the document, and undo/redo do not add entries.
- Choose **Reader Options → Clear All Annotations…**, then **Clear All** to remove handwriting, highlights, and text notes added in PDF Notes from every page of the open document. Bookmarks, your reading position, and the PDF itself stay unchanged. Tap **Undo** once to restore everything before closing the reader. The trash button still clears just the current page.

## Project Structure

- `src/Models.h`, `src/Models.m` — `Stroke`, `TextNote`, `AnnotationStore` (single-load per-document store, 45-step Undo/Redo, bookmarks, reading position, atomic XML plist persistence, and library file-move/rename migration), and `PDFWeakTimerTarget`.
- `src/PDFDoc.h`, `src/PDFDoc.m` — Thread-safe `CGPDFDocumentRef` engine, DJB2 margin-trim cache (`PDFNotesTrims`), Paper/Sepia/Night rendering themes, PDF Outline (Table of Contents) parser, `CGPDFScannerRef` text search, streaming vector PDF exporter, and vector notebook PDF generator.
- `src/PageView.h`, `src/PageView.m` — Zoom-aware & theme-aware Retina page view, `kCGBlendModeMultiply` marker ink blending, incremental `O(1)` quadratic Bezier live stroke path, Hold-to-Snap straight line, non-destructive staged segment-to-segment eraser, and draggable sticky notes.
- `src/NavigationSheetController.h`, `src/NavigationSheetController.m` — Modal browser with async cached Page Thumbnails grid, PDF Outline (TOC), and Bookmarked/Annotated pages list.
- `src/ReaderViewController.h`, `src/ReaderViewController.m` — Virtualized reader viewport (`~3–4` active pages in RAM regardless of document length), rotation-safe scroll anchors, responsive floating dock, 9-swatch + rainbow hue & thickness style panel, in-PDF text search bar, and vector export options.
- `src/LibraryViewController.h`, `src/LibraryViewController.m` — Cover thumbnails, live search across folders, sorting, built-in Blank/Ruled/Grid/Dotted/Cornell notebook generator, folder creation, and annotation-preserving Rename/Move/Duplicate/Delete.
- `src/PDFDesignTokens.h`, `src/PDFDesignTokens.m`, `src/PDFTheme.h`, `src/PDFTheme.m` — Shared semantic color roles, type scale, spacing and dock metrics (UIKit-free and host-tested), plus their `UIColor`/`UIFont` accessors.
- `src/InkPresets.h`, `src/InkPresets.m` — UIKit-free named pen and marker presets (tool, color, thickness; up to 12) stored in `NSUserDefaults`; host-tested.
- `src/PDFTextSearch.h`, `src/PDFTextSearch.m` — UIKit-free in-PDF search matching (snippets, 5-per-page and 200-result limits) and the result, limit and no-text-layer messages; host-tested.
- `src/PDFIcons.h`, `src/PDFIcons.m` — 20 CoreGraphics vector template icons.
- `src/AppDelegate.h`, `src/AppDelegate.m`, `src/main.m` — App lifecycle & external `"Copy to PDF Notes"` / `Inbox` import handling.
- `Resources/` — `Info.plist` and app icons.
- `build.sh` — Cross-compiles `armv7-apple-ios9.0` against `iPhoneOS9.3.sdk`, signs with `ldid` (dual SHA-1 + SHA-256 `CodeDirectory`), and packages `PDFNotes.ipa`.

## Building

```bash
./build.sh
```

Output IPA: `PDFNotes.ipa` in the repository root.

## Backward Compatibility

- Bundle Identifier: `com.pdfnotes.ios9` (unchanged for in-place upgrades).
- Existing `Documents/Annotations/*.plist` (`v1` flat arrays and `v2` page maps) and `Library/Caches/PDFNotesTrims/*.plist` caches load seamlessly without losing a single stroke.
