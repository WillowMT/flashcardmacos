# FlashDeck — macOS Flashcard App Design

Date: 2026-06-12
Status: Implemented in this session (autonomous run; spec supplied by user was complete, so design decisions below were made without interactive brainstorming).

## Summary

FlashDeck is a local-first, native macOS (Sonoma+) flashcard application built with SwiftUI,
SwiftData, and MVVM. Users import CSV files as decks, organize decks in nested folders
(Finder-style sidebar), study with an Anki-style SM-2 spaced repetition scheduler, browse and
bulk-edit cards in a spreadsheet-like table, view live statistics with Swift Charts, and export
decks back to CSV losslessly (custom columns and column order preserved).

## Architecture (MVVM, layered)

| Layer | Contents |
|---|---|
| UI | SwiftUI views: sidebar, card browser (Table), study mode (3D flip), stats dashboard, import mapping sheet |
| ViewModels | `AppModel` (selection, library ops), `StudyViewModel`, `ImportViewModel`, `StatisticsViewModel` — all `@Observable`, `@MainActor` |
| Spaced Repetition Engine | `SchedulingAlgorithm` protocol + `SM2Scheduler`; operates on `CardSnapshot` value types so the algorithm is replaceable and unit-testable without SwiftData |
| CSV Layer | `CSVParser` (RFC 4180 state machine, BOM, CRLF, quoted fields), `CSVExporter` (proper escaping), `ColumnMapper` (header auto-detection), `CSVImporter` (`@ModelActor`, batched background inserts) |
| Persistence | SwiftData models: `Folder` (nested), `Deck`, `Card`, `ReviewLog`; cascade deletes; custom fields as JSON `Data` on `Card` |
| Statistics | `StatisticsEngine` — pure functions over value samples (review counts, retention, streak, heatmap, forecast) |
| Search/Filter | `SearchFilter` query parser (`tag:`, `difficulty:`, `due:`, `status:`, `folder:`, `deck:` + free text) and `FuzzyMatcher` (contains + bounded edit distance) |

## Key decisions

1. **SwiftData over Core Data** — modern API, `@Query` live updates, `@ModelActor` for background
   imports. Swift 5 language mode for pragmatic concurrency.
2. **Lossless CSV round-trip** — `Deck.columnOrder` keeps the original header order;
   `Deck.mapping` records header → field assignments; unmapped columns live in
   `Card.customFields` (JSON). Export walks `columnOrder` so re-import is identity-shaped.
3. **Scheduler isolation** — engine consumes/returns plain structs (`CardSnapshot`,
   `SchedulingResult`); the study view model adapts SwiftData models to snapshots. Swapping in
   FSRS later means implementing one protocol.
4. **Spreadsheet browser** — SwiftUI `Table` with a single custom `CardSortComparator` type so
   built-in fields *and* dynamic custom-field columns are sortable; inline `TextField` editing;
   multi-select bulk actions.
5. **3D flip** — two pre-rendered faces, `rotation3DEffect` on the Y axis with perspective,
   spring animation; back face pre-rotated 180° so text is never mirrored. Honors Reduce Motion
   (crossfade fallback).
6. **Project format** — Xcode `PBXFileSystemSynchronizedRootGroup` (objectVersion 77): the
   pbxproj references the `FlashDeck/` and `FlashDeckTests/` folders, so files on disk are the
   source of truth.

## Data model

- `Folder`: name, parent?, children (cascade), decks (cascade), sortIndex
- `Deck`: name, folder?, cards (cascade), columnOrder `[String]`, mappingData (JSON), timestamps
- `Card`: front, back, notes, tags `[String]`, difficulty, source, example, customData (JSON),
  createdAt/modifiedAt, rowIndex (CSV order) + scheduling: state, ease, intervalDays, dueDate,
  lapses, reps, stepIndex; reviews (cascade)
- `ReviewLog`: date, rating, stateBefore, intervalBefore/After, easeAfter, secondsElapsed

## SM-2 behavior

Learning steps 1m/10m; graduate 1d (Good) / 4d (Easy); review: Hard ×1.2 (ease −0.15),
Good ×ease, Easy ×ease×1.3 (ease +0.15); Again on review = lapse (ease −0.2, relearn step,
next interval = 20% of previous, min 1d); ease floor 1.3; max interval 100y. Deterministic
(no fuzz) for testability.

## Testing

XCTest unit suites for: CSV parser (quotes, CRLF, BOM, embedded newlines), exporter
round-trips, column auto-detection, SM-2 transitions (new→learning→review, lapses, ease
bounds), filter query parsing/matching, fuzzy matcher, statistics engine (streak, retention,
forecast), and the import actor (in-memory ModelContainer).

## Error handling

Import failures (undecodable file, empty CSV) surface as alerts with the file name; the import
actor saves in batches and rolls back the in-flight deck on thrown errors. Export writes are
atomic. All destructive actions (delete folder/deck/cards) confirm via dialog.
