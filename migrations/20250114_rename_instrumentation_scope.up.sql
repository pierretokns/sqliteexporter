-- This migration was converted to a no-op after the init migration was updated to use instrumentation_scope_* names.
-- It remains for databases created with older migrations that added instrumentation_library_* columns.
-- For old databases, the down migration will handle renaming the columns back if needed.
SELECT 1; -- No-op placeholder statement
