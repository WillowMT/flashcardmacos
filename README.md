# FlashDeck

A polished, local-first flashcard app for macOS. Import CSV files as decks, organize them in
Finder-style folders, study with spaced repetition, edit cards in a spreadsheet-like browser,
track your progress on a live statistics dashboard, and export everything back to CSV —
losslessly. No accounts, no cloud, no subscriptions.

Built with SwiftUI, SwiftData, and Swift Charts. Requires macOS 14.4 (Sonoma) or newer.

## Building

```sh
open FlashDeck.xcodeproj        # build & run with ⌘R
# or from the command line:
xcodebuild -project FlashDeck.xcodeproj -scheme FlashDeck build
xcodebuild -project FlashDeck.xcodeproj -scheme FlashDeck test
```

The project uses Xcode 16+ file-system-synchronized groups: files on disk under `FlashDeck/`
and `FlashDeckTests/` are automatically part of the targets — no project-file editing needed
when adding files.

Try it out with the files in `SampleData/` — drag them anywhere into the window.

## Features

### Library
- Nested folders with deck counts, like Finder. Create, rename, delete via context menus.
- Drag decks (and folders) between folders; drop CSV files onto a folder to import there.
- Due-count badges on every deck.

### CSV import
- Drag-and-drop or File ▸ Import CSV… (⌘I), multiple files at once.
- RFC 4180 parser: quoted fields, escaped quotes, embedded commas/newlines, CR/LF/CRLF,
  UTF-8 (with BOM) and Latin-1 fallback.
- Column auto-detection (`question`/`front`/`term` → Front, `answer`/`back` → Back, …) with a
  mapping sheet to override: map each column to a built-in field, keep it as a custom field,
  or skip it.
- Imports run on a background actor in batches — the UI never freezes, even for huge files.

### Flexible schema
Cards have Front, Back, Notes, Tags, Difficulty, Source, Example, created/modified dates —
plus **custom fields**: unknown CSV columns are preserved on each card, editable in the
inspector, shown on the card back, searchable, and exported.

### CSV export
- Export a whole deck, the current selection, or the filtered view (toolbar ▸ Export).
- Preserves the original column order, custom fields, and row order with proper escaping —
  exports re-import cleanly.

### Study mode
- One card at a time, focused layout, premium 3D flip animation (spring-driven,
  hardware-accelerated; falls back to a crossfade when Reduce Motion is on).
- Again / Hard / Good / Easy grading with next-interval previews on each button.
- Keyboard-first: **Space** flips, **1–4** grade.

### Spaced repetition
Anki-style SM-2: learning steps (1m, 10m), graduation at 1d (4d for Easy), ease factor
(2.5 start, 1.3 floor), Hard ×1.2, Easy bonus ×1.3, lapses drop ease by 0.2 and relearn at
20% of the old interval. The engine is behind a `SchedulingAlgorithm` protocol operating on
plain value types, so a different algorithm (e.g. FSRS) can be swapped in.

### Card browser
Spreadsheet-like table: sortable columns (Front, Back, Tags, State, Due, Ease, Reviews, plus
the deck's custom columns), inline cell editing, multi-select, and right-click bulk actions —
add tags, set difficulty, move to deck, duplicate, reset progress, export, delete. A detail
inspector edits every field, custom fields, and shows full scheduling info. Edits autosave.

### Search & filtering
Instant, fuzzy (typo-tolerant), case/diacritic-insensitive search across all fields including
custom ones. Structured filters combine with free text, ANDed together:

```
tag:japanese  difficulty:hard  due:today|tomorrow|week|overdue  status:new|learning|review|relearning|due
folder:languages  deck:n5  "exact phrase"
```

### Statistics
Live dashboard (library-wide and per-deck): reviews today/week/month/all-time, retention
rate, success rate, average answer quality, learning streak, new cards completed, due-now
count, 30-day activity line chart, answer distribution, 30-day due forecast, and a 26-week
heatmap. Updates immediately after every review.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N / ⇧⌘N / ⌥⌘N | New card / deck / folder |
| ⌘I | Import CSV |
| ⇧⌘E | Export deck |
| ⌘1 / ⌘2 / ⌘3 | Study / Browse / Stats tab |
| ⌘4 | Library statistics |
| Space | Show answer |
| 1 2 3 4 | Again · Hard · Good · Easy |
| ⌘F | Search |

## Architecture

MVVM with strict layering; every layer below the view models is UI-free and unit-tested.

```
FlashDeck/
├── App/            FlashDeckApp (entry, ModelContainer), AppCommands (menu bar)
├── Models/         SwiftData: Folder, Deck, Card, ReviewLog + shared enums
├── Scheduling/     SchedulingAlgorithm protocol, SM2Scheduler (pure, swappable)
├── Services/       CSVParser, CSVExporter, ColumnMapper, CSVImporter (@ModelActor),
│                   ExportService, SearchFilter, FuzzyMatcher, StatisticsEngine
├── ViewModels/     AppModel, StudyViewModel, ImportViewModel, StatisticsViewModel
├── Views/          Sidebar, Browser (Table + inspector), Study (3D flip), Stats, Import
└── Support/        Small shared extensions
FlashDeckTests/     56 unit tests: CSV, mapping, SM-2, search, stats, import/export round-trips
```

Key decisions and trade-offs are documented in
`docs/superpowers/specs/2026-06-12-flashdeck-design.md`.

### Persistence
SwiftData store in the app container. Cascade deletes (folder → decks → cards → review logs).
Custom fields are JSON on the card; the deck stores the original CSV header order and the
import mapping so exports reproduce the source structure. Window frames, the selected tab,
search text, and preferences (new cards per session — see Settings, ⌘,) survive restarts.

### Accessibility
VoiceOver labels throughout (cards announce question/answer state, stats tiles read as
sentences), full keyboard operation, Reduce Motion honored in the flip animation, and system
colors/materials for contrast and dark mode.

## Privacy
Sandboxed; file access is limited to files you choose or drop. Everything stays on your Mac.
