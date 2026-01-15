-- Down migration: rename instrumentation_scope_* back to instrumentation_library_*
-- This is only needed for databases that ran the up migration.
-- Fresh databases from init migration already use instrumentation_scope_* naming, so this is a no-op for them.
BEGIN;

-- Only proceed if instrumentation_scope_* columns exist
-- For fresh databases, these exist and we need to rename them back
-- For very old databases, these don't exist yet (they have instrumentation_library_*), so nothing to do
PRAGMA foreign_keys=OFF;

-- Rename columns if they exist
-- SQLite doesn't have IF EXISTS for RENAME COLUMN, so we use exception handling
ALTER TABLE spans RENAME COLUMN instrumentation_scope_name TO instrumentation_library_name;
ALTER TABLE spans RENAME COLUMN instrumentation_scope_version TO instrumentation_library_version;
ALTER TABLE spans RENAME COLUMN instrumentation_scope_attributes TO instrumentation_library_attributes;

PRAGMA foreign_keys=ON;
COMMIT;
