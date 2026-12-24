---
name: database-management
description: Design and maintain Vynl's on-device SQLite database schema, repositories, migrations, and local-only persistence guarantees.
---

# Database Management Skill

Use this skill during Phase 2+ when designing or modifying SQLite tables, queries, migrations, indexing, or local library/playlist/history persistence.

## Responsibilities

- Maintain Vynl's on-device relational schema in `sqflite` (`tracks`, `excluded_folders`, `scan_state`, plus future `playlists`, `playlist_entries`, `queue_snapshots`, `listening_history`, `source_configs`).
- Keep database row structures (`DbTrackRecord`, raw maps) strictly inside `data/` and map cleanly to domain entities (`LibraryTrack`, `LibraryAlbum`, `LibraryArtist`).
- Ensure safe, lossless, versioned schema migrations across app upgrades.
- Keep queries fast for large personal libraries (thousands of local tracks) through proper SQLite indexes and batched transactions.

## Required Workflow

1. Read `ARCHITECTURE.md` Section 4 (Data Persistence Strategy) and `PRIVACY.md` before adding tables or columns.
2. Design normalized relational tables with explicit uniqueness constraints, indexes, and foreign keys (`PRAGMA foreign_keys = ON`).
3. Increment `LibraryDatabase.schemaVersion`, write deterministic `onUpgrade` migration steps preserving existing rows and user state (`is_liked`, playlists), and add migration tests before changing persisted schemas.
4. Execute bulk inserts/updates/deletes (such as library rescans) inside a single SQLite transaction (`txn.batch()`).

## Engineering Standards

- **On-device only**: Never sync SQLite rows or listening history to external servers automatically.
- **SQLite compatibility (`minSdk 24`)**: Support Android 7.0+ SQLite versions—avoid `ON CONFLICT DO UPDATE` syntax (SQLite 3.24+); use explicit insert/update batch operations instead of `ConflictAlgorithm.replace` on user-annotated rows so `id` and `is_liked` are preserved.
- **Indexed lookups**: Index columns used for search, sorting, and joins (`title`, `artist`, `album`, `album_key`, `folder_path`, `is_liked`).
- **Incremental rescanning**: Reconcile local library scans using modification timestamps and file sizes so unchanged files are skipped and user state survives rescans.
- **No sensitive secrets in SQLite/SharedPreferences**: If an explicitly user-enabled external source later requires tokens/passwords, keep credentials in Android Keystore-backed secure storage (`flutter_secure_storage`), storing only non-secret source configuration metadata in SQLite.

## Common Mistakes to Avoid

- Using destructive `DROP TABLE` / wipe-on-upgrade migrations that erase user liked tracks and playlists.
- Running N+1 queries inside UI list builders when scrolling albums or tracks.
- Coupling UI widgets directly to raw SQLite maps or `DbTrackRecord`.
- Storing recommendation profiles or telemetry counters disguised as listening history.

## Testing and Verification Requirements

- Write unit and widget tests using in-memory SQLite (`sqflite_common_ffi` + `databaseFactoryFfiNoIsolate` in `testWidgets` + `LibraryDatabase.openInMemory()`) covering CRUD operations, duplicate prevention, incremental diffing, excluded folders, sorting/filtering, and liked-state preservation.
- Write migration tests verifying upgrades from prior schema versions preserve user data.

## Project-Specific Constraints

- **Home Activity Scope**: Local library and future `listening_history` tables exist solely to render the user's own local music and activity on Home—never transmit them externally or feed recommendation engines.
- **License Check**: Ensure any database package uses `GPL-3.0-only`-compatible licensing (`sqflite` and `sqflite_common_ffi` are `BSD-2-Clause`).
