# Usage

![Profile editor](../assets/profile-en.png)

## Profiles

A profile stores:

- Color or grayscale.
- Resolution: 75, 100, 150, 200, 300, 600, 1200 dpi, or a custom value.
- Format: PDF + OCR, PDF + OCR + TXT, PDF, or PNG.
- JPEG quality when OCR is used.

Paper size or crop is **not** part of the profile: it is chosen for each page.

Create, edit, duplicate, and delete profiles from the start screen. The profile is fixed when the document starts; to change profiles, save and start a new document.

## Scan

1. Choose a profile and press **Scan**.
2. **Automatic** is used by default; it detects the paper or document edge.
3. To choose the size before scanning, use **Scan with options…**.
4. The page appears in the list. You can keep scanning, insert, replace, move, or delete pages.

The app keeps the full scan of every page, so you can enlarge the crop or recover the whole sheet later.

## Scan and split

It lets you use the whole scanner glass:

- Four receipts placed at once, each in its own file.
- Two A5 sheets side by side, each as a page of the same document.

1. On the start screen, press **Scan and split…**. Inside an open document it is also in the **Scan** button menu.
2. The app scans the **entire surface** and looks for several areas.
3. Review the detected areas:
   - Drag an area to move it.
   - Drag its corners to resize it.
   - **Add area** draws a new one.
   - **Split** cuts along the widest white corridor.
   - **Rotate all** fixes a sideways scan.
   - **Sort** applies reading order.
4. Choose **Save as**:
   - **One document**: all areas become pages of the same PDF.
   - **Separate documents**: each area becomes its own file.
5. Press **Add N pages** or **Create N documents**.

In a batch, the sidebar groups pages by document. You can rename each document and the name is used for the file. **Save all** creates one file per document; OCR runs separately for each one.

If detection does not find multiple areas, the full scan appears as a single area and you can split it manually. Automatic detection is a convenience, not a requirement.

With a PNG profile only one image per document can be saved; splitting several areas creates separate documents.

## Review and edit

With a page selected you can:

- **Replace**: scan it again in the same position.
- **Change size**: recalculate the crop from the full scan.
- **Crop**: A4/A5/Photo/Receipt/1:1/4:3/Free presets or free crop.
- **Rotate**: 90° left, 90° right, or 180°.
- **Move**: drag the thumbnail or use Move Up/Down.
- **Reset**: return to the original page.
- **Delete**: undoable while the document is open.

Undo and redo are in the toolbar and in `Cmd+Z` / `Cmd+Shift+Z`.

## OCR and saving

OCR runs **when saving**, not while scanning or cropping. This lets you edit the page without running OCR again.

- **PDF + OCR**: searchable PDF with selectable text.
- **PDF + OCR + TXT**: also creates a `.txt` with the text from all pages.
- **PDF**: image only, no OCR.
- **PNG**: one image per document.

When saving, pages are merged in their current order. The final file is saved to the configured scans folder.

## Drafts

Every change is saved automatically as a draft. If you close the app without finishing, the document appears in **Unfinished drafts** next time and you can recover or discard it.

Drafts are deleted when the document is saved or discarded. Until then they may use disk space.

## Scans folder

Default: `~/Pictures/OpenDeskScan`.

You can change it from the app menu. Old scans in `~/Pictures/Escaneos` are not moved automatically; on first launch the app offers to use that folder or copy the files.

## Printing

The app can create an IP print queue with the bundled driver. See [Wi-Fi](WIFI.md) to set up the printer and the queue.
