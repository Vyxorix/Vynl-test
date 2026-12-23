---
name: database-management
description: Design and maintain Vynl's on-device Drift (SQLite) database schema, DAOs, migrations, and local-only persistence guarantees.
---

# Database Management Skill

Use this skill during Milestone 2+ when designing or modifying Drift tables, SQLite queries, migrations, indexing, or local library/playlist/history persistence.

## Responsibilities

- Maintain Vynl's on-device relational schema in Drift (`tracks`, `albums`, `artists`, `playlists`, `playlist_entries`, `queue_snapshots`, `listening_history`, `source_configs`).
- Ensure safe, lossless, versioned schema migrations across app upgrades.
- Keep queries fast for large personal libraries (thousands of local tracks) through proper SQLite indexes and batched transactions.

## Required Workflow

1. Read `ARCHITECTURE.md` Section 4 (Data Persistence Strategy) and `PRIVACY.md` before adding tables or columns.
2. Design normalized relational tables with explicit foreign keys and `ON DELETE` rules.
3. Increment `schemaVersion`, write deterministic `MigrationStrategy` steps (`onCreate`, `onUpgrade`), and add migration tests before changing persisted schemas.
4. Profile bulk inserts/updates (such as library rescans) inside single SQLite transactions (`batch`).

## Engineering Standards

- **On-device only**: Never sync SQLite rows or listening history to external servers automatically.
- **Indexed lookups**: Index columns used for search, sorting, and joins (`title`, `artistId`, `albumId`, `filePath`, `playedAt`).
- **Incremental rescanning**: Reconcile local library scans using modification timestamps / file paths so playlists and play counts are preserved across rescans unless tracks are actually removed.
- **No sensitive secrets in SQLite/SharedPreferences**: If an explicitly user-enabled external source later requires tokens/passwords, keep credentials in Android Keystore-backed secure storage (`flutter_secure_storage`), storing only non-secret source configuration metadata in SQLite.

## Common Mistakes to Avoid

- Using destructive `deleteTable` / wipe-on-upgrade migrations that erase user playlists and listening history.
- Running N+1 queries inside UI list builders when scrolling albums or tracks.
- Coupling UI widgets directly to generated Drift table classes instead of domain entities/repositories.
- Storing recommendation profiles or telemetry counters disguised as listening history.

## Testing and Verification Requirements

- Write unit tests using in-memory SQLite (`NativeDatabase.memory()`) covering CRUD operations, foreign key cascades, playlist ordering, and incremental rescan reconciliation.
- Write migration tests verifying upgrades from prior schema versions preserve user playlists and metadata.

## Project-Specific Constraints

- **Home Activity Scope**: Local `listening_history` exists solely to render the user's own recent plays and statistics on Home—never transmit it externally or feed recommendation engines.
- **License Check**: Ensure any SQLite/Drift native wrapper (`sqlite3_flutter_libs`) uses `GPL-3.0-only`-compatible licensing.
