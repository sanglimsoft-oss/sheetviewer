# XLSX & CSV Viewer

Open-source spreadsheet file viewer by SanglimSoft for iOS and Android. 한국어 이름: 스프레드시트 뷰어

No ads, no account, no network. Files stay on your device.

| Recent files | Sheet | Cell |
|---|---|---|
| <img src="docs/home.png" width="240" alt="Recently opened files"> | <img src="docs/sheet.png" width="240" alt="A workbook with sheet tabs and a frozen header"> | <img src="docs/cell.png" width="240" alt="Reading and copying one cell"> |

## Features

- Opens `.xlsx`, `.xlsm`, `.csv` and `.tsv` from the system file picker or from
  "Open with" in mail, files and messaging apps
- Sheet tabs, frozen header rows and columns, merged cells, basic cell formats
- Pan, pinch zoom, column auto fit, search across all sheets, go to a cell by its reference
- Tap a cell to read and copy its whole content
- Recent files with the last sheet and position (file contents are not stored)
- Export a sheet as CSV or PDF
- Clear messages for password protected, damaged and unsupported files
- English and Korean, light and dark

It is a viewer: it does not edit files or recalculate formulas (saved results are
shown). Charts, pivot tables, macros and legacy `.xls` files are not supported.
PDF export is limited to 100 pages.

## Code

- `lib/` — the Flutter app
- `android/`, `ios/` — file pickers, "Open with" and PDF drawing
- `packages/sheetviewer_core/` — reading and formatting, in pure Dart

## Build

Requires Flutter and, for iOS, Xcode (iOS 15.0 or later).

```sh
flutter pub get
flutter run
flutter test
```

## License

Apache-2.0. The SanglimSoft name, the app name and the icons are not included; see `NOTICE`.
