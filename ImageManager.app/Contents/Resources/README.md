# Image Archive Manager

A native macOS application for managing, browsing, and organizing image archives.

## Requirements
- macOS 14.0+ (Sonoma)
- Xcode 15+

## Xcode Project Setup

1. **Create a new Xcode project:**
   - File → New → Project → macOS → App
   - Product Name: `ImageArchiveApp`
   - Interface: **SwiftUI**
   - Language: **Swift**
   - Uncheck "Include Tests" for now

2. **Set deployment target:**
   - Click the project in the navigator → target → General
   - Set Minimum Deployments → macOS 14.0

3. **Add all source files from this folder:**
   - Delete the default `ContentView.swift` Xcode generates
   - Drag all files from this repo into the Xcode project navigator,
     maintaining the folder groups (Models, Services, ViewModels, Views)
   - When prompted, choose "Copy items if needed" and add to the app target

4. **Configure Sandbox entitlements:**
   - Click the project → target → Signing & Capabilities
   - Click "+ Capability" → add **App Sandbox**
   - Under "File Access", set **User Selected File** → **Read/Write**
     (needed for NSOpenPanel + file copy operations)

5. **Build & run (⌘R)**

## File Structure

```
ImageArchiveApp/
├── ImageArchiveApp.swift          # @main App entry point + menu commands
│
├── Models/
│   ├── ImageFile.swift            # Core data model (DateSource, ParsedDate, ImageFile)
│   └── ExportConfig.swift         # CopyConfig, ExportListConfig, enums
│
├── Services/
│   ├── DateParser.swift           # Multi-format filename date parser (YYMMDD priority 1)
│   ├── FileScanner.swift          # Async recursive directory scanner
│   ├── MetadataExtractor.swift    # ImageIO EXIF extraction + thumbnail generation
│   ├── FileCopier.swift           # Copy + rename + folder structure logic
│   └── ExportService.swift        # File list export (txt/csv) + clipboard
│
├── ViewModels/
│   └── LibraryViewModel.swift     # Central state: scan, filter, sort, selection
│
└── Views/
    ├── ContentView.swift          # Root layout + toolbar + sheet presenters
    ├── SidebarView.swift          # Year filter, sort, date-source toggle
    ├── GalleryView.swift          # Grid + list views, thumbnail cells
    ├── ThumbnailView.swift        # Lazy-loading thumbnail image view
    ├── DateConflictView.swift     # Conflict resolution table
    ├── CopyExportView.swift       # Copy wizard (destination, structure, rename)
    └── FileListExportView.swift   # Export filename list with live preview
```

## Date Parser Priority Order

Per spec, YYMMDD is checked **first**:

| Priority | Pattern             | Example            |
|----------|---------------------|--------------------|
| 1        | YYMMDD              | `261231.jpg`       |
| 2        | YYYYMMDD            | `20261231.jpg`     |
| 3        | YYYY-MM-DD          | `2026-12-31.jpg`   |
| 4        | YYYY_MM_DD          | `2026_12_31.jpg`   |
| 5        | YYYY MM DD          | `2026 12 31.jpg`   |
| 6        | YYYY MonthName D    | `2017 jun 2.jpg`   |
| 7        | D MonthName YYYY    | `2 June 2017.jpg`  |
| 8        | MonthName D YYYY    | `Jun 2 2017.jpg`   |
| 9        | YYYYMM (partial)    | `202406.jpg`       |
| 10       | YYYY only           | `2017.jpg`         |

## Features

- **Gallery** — grid or list view, lazy thumbnail loading via ImageIO (no full image loads)
- **Sorting** — by date, filename, file size, or folder path
- **Filtering** — by year (multi-select), month, date source, conflicts only, search text
- **Date sources** — EXIF metadata or filename parsing, user-switchable per library
- **Conflict resolver** — table of all images where metadata vs filename date differ > N days;
  resolve per-row or bulk; supports manual date entry
- **Copy wizard** — choose destination, folder structure (flat/year/year+month/mirror),
  rename strategy (keep/sequential/date/date+seq), conflict handling
- **File list export** — filename-only, relative path, or full path; plain text or CSV;
  copy to clipboard or save to file
- **Non-destructive** — never modifies originals; all operations are copy-based
