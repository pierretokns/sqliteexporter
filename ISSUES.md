# SQLite Exporter - 2025 Modernization Roadmap

Generated: 2025-01-14
Branch: `feature/2025-codebase-modernization`

This document outlines all required updates to bring the sqliteexporter codebase up to current OpenTelemetry standards and fix identified issues.

---

## Executive Summary

The codebase was last significantly updated in early 2024 (v0.95.0 of OTEL Collector). Major updates needed:

| Category | Current | Target | Priority |
|----------|---------|--------|----------|
| OTEL Collector | v0.95.0 | v0.143.x | High |
| OTEL Go SDK | v1.23.1 | v1.39.x | High |
| go-sqlite3 | v1.14.19 | v1.14.33 | High (security) |
| golang-migrate | v4.17.0 | v4.19.1 | High (security) |
| Go version | 1.21 | 1.24+ | High |

---

# Epic 1: Critical Bug Fixes

**Priority: P0 - Immediate**
**Estimated effort: 2-4 hours**

These bugs can cause resource exhaustion, data corruption, or crashes in production.

## Ticket 1.1: Fix Prepared Statement Resource Leak

**File:** `sqlite_exporter.go`
**Lines:** 179, 235, 260
**Severity:** HIGH

### Problem
`PrepareContext` is called inside loops but statements are never closed, causing memory and file descriptor leaks.

```go
// Line 179 - inside span loop
stmt, err := tx.PrepareContext(ctx, insertSpanQ)
// stmt is NEVER closed
```

### Solution
Option A (minimal): Add `defer stmt.Close()` after each `PrepareContext`
Option B (recommended): Prepare statements once before the loops and reuse them

### Acceptance Criteria
- [ ] All prepared statements are closed after use
- [ ] No memory growth observed during high-volume trace ingestion
- [ ] Unit test added to verify no resource leaks

---

## Ticket 1.2: Fix Transaction Rollback on Error

**File:** `sqlite_exporter.go`
**Lines:** 140-287
**Severity:** HIGH

### Problem
`defer tx.Commit()` is called unconditionally on line 145, but when errors occur the function returns without rollback.

```go
tx, err := e.db.BeginTx(ctx, nil)
if err != nil {
    return fmt.Errorf("failed to start transaction: %w", err)
}
defer tx.Commit()  // Always commits, even after errors!
```

### Solution
Use named return value and conditional commit/rollback:

```go
func (e *sqliteExporter) ConsumeTraces(ctx context.Context, traces ptrace.Traces) (err error) {
    tx, err := e.db.BeginTx(ctx, nil)
    if err != nil {
        return fmt.Errorf("failed to start transaction: %w", err)
    }
    defer func() {
        if err != nil {
            tx.Rollback()
        } else {
            err = tx.Commit()
        }
    }()
    // ... rest of function
}
```

### Acceptance Criteria
- [ ] Transaction rolls back on any error during processing
- [ ] Commit only happens on successful completion
- [ ] Test verifies partial batch failure doesn't commit partial data

---

## Ticket 1.3: Add Nil Check in Shutdown

**File:** `sqlite_exporter.go`
**Lines:** 80-82
**Severity:** MEDIUM

### Problem
`Shutdown` calls `e.db.Close()` without nil check, can panic if called before initialization or after failed init.

### Solution
```go
func (e *sqliteExporter) Shutdown(ctx context.Context) error {
    if e.db != nil {
        return e.db.Close()
    }
    return nil
}
```

### Acceptance Criteria
- [ ] Shutdown is safe to call even if Start was never called
- [ ] Shutdown is safe to call multiple times
- [ ] Test added for shutdown edge cases

---

## Ticket 1.4: Add Nil Check in hashResource

**File:** `internal/transform/span.go`
**Lines:** 155-159
**Severity:** MEDIUM

### Problem
`hashResource` doesn't check for nil resource, will panic.

### Solution
```go
func hashResource(res *resource.Resource) uint64 {
    if res == nil {
        return 0
    }
    h := fnv.New64a()
    h.Write([]byte(res.Encoded(attribute.DefaultEncoder())))
    return h.Sum64()
}
```

### Acceptance Criteria
- [ ] Function handles nil resource without panic
- [ ] Test added for nil resource case

---

# Epic 2: Dependency Updates (Security)

**Priority: P0 - Immediate**
**Estimated effort: 1-2 hours**

These updates address known security vulnerabilities.

## Ticket 2.1: Update go-sqlite3 to v1.14.33

**File:** `go.mod`
**Current:** v1.14.19
**Target:** v1.14.33

### Security Issues Addressed
- CVE-2025-29087 (SQLite 3.44.0-3.49.0)
- CVE-2025-29088 (DoS via integer overflow)
- CVE-2025-6965 (Critical memory corruption, CVSS 9.8)

### Command
```bash
go get github.com/mattn/go-sqlite3@v1.14.33
go mod tidy
```

### Acceptance Criteria
- [ ] go.mod updated to v1.14.33
- [ ] All tests pass
- [ ] CGO builds successfully

---

## Ticket 2.2: Update golang-migrate to v4.19.1

**File:** `go.mod`
**Current:** v4.17.0
**Target:** v4.19.1

### Security Issues Addressed
- CVE-2025-22874 (crypto/x509)
- CVE-2025-0913 (O_CREATE handling)
- CVE-2025-4673 (Proxy header persistence)
- CVE-2025-22870 (Proxy bypass)

### Command
```bash
go get github.com/golang-migrate/migrate/v4@v4.19.1
go mod tidy
```

### Note
Requires Go 1.24+ for full compatibility.

### Acceptance Criteria
- [ ] go.mod updated to v4.19.1
- [ ] Migrations still work correctly
- [ ] All tests pass

---

## Ticket 2.3: Upgrade Go Version to 1.24+

**File:** `go.mod`
**Current:** `go 1.21`
**Target:** `go 1.24`

### Reason
- Required by golang-migrate v4.19.1
- Required by OTEL Go SDK v1.39.0

### Changes Required
```go
// go.mod
go 1.24
```

### Acceptance Criteria
- [ ] go.mod updated to 1.24
- [ ] All tests pass with Go 1.24
- [ ] CI/CD updated if applicable

---

# Epic 3: OTEL Collector API Update

**Priority: P1 - High**
**Estimated effort: 4-6 hours**

Update to latest OTEL Collector APIs (v0.95.0 -> v0.143.x).

## Ticket 3.1: Rename CreateSettings to Settings

**File:** `factory.go`
**Line:** 42

### Problem
`exporter.CreateSettings` was renamed to `exporter.Settings` in recent collector versions.

### Change Required
```go
// OLD
func createTracesExporter(
    ctx context.Context,
    set exporter.CreateSettings,
    cfg component.Config,
) (exporter.Traces, error) {

// NEW
func createTracesExporter(
    ctx context.Context,
    set exporter.Settings,
    cfg component.Config,
) (exporter.Traces, error) {
```

### Acceptance Criteria
- [ ] Type renamed to `exporter.Settings`
- [ ] Compiles against latest collector version
- [ ] All tests pass

---

## Ticket 3.2: Update OTEL Collector Dependencies

**File:** `go.mod`

### Changes Required
```go
// Update all collector modules to v0.143.x
go.opentelemetry.io/collector/component v0.143.0
go.opentelemetry.io/collector/consumer v0.143.0
go.opentelemetry.io/collector/exporter v0.143.0
go.opentelemetry.io/collector/confmap v0.143.0
go.opentelemetry.io/collector/pdata v1.22.0
```

### Acceptance Criteria
- [ ] All collector dependencies updated
- [ ] API compatibility issues resolved
- [ ] Tests pass
- [ ] Builder config updated if needed

---

## Ticket 3.3: Update OTEL Go SDK Dependencies

**File:** `go.mod`

### Changes Required
```go
go.opentelemetry.io/otel v1.39.0
go.opentelemetry.io/otel/sdk v1.39.0
go.opentelemetry.io/otel/trace v1.39.0
```

### Acceptance Criteria
- [ ] All SDK dependencies updated
- [ ] SpanExporter interface still compatible
- [ ] Tests pass

---

# Epic 4: Semantic Convention Updates

**Priority: P2 - Medium**
**Estimated effort: 2-3 hours**

Update terminology from "InstrumentationLibrary" to "InstrumentationScope".

## Ticket 4.1: Rename Database Columns

**New migration file:** `migrations/YYYYMMDDHHMMSS_rename_instrumentation_scope.up.sql`

### Changes Required
```sql
ALTER TABLE spans RENAME COLUMN instrumentation_library_name TO instrumentation_scope_name;
ALTER TABLE spans RENAME COLUMN instrumentation_library_version TO instrumentation_scope_version;
ALTER TABLE spans RENAME COLUMN instrumentation_library_attributes TO instrumentation_scope_attributes;
```

### Acceptance Criteria
- [ ] Migration file created
- [ ] Down migration created
- [ ] Tests updated to use new column names

---

## Ticket 4.2: Update SQL Queries and Code

**Files:** `sqlite_exporter.go`, `sqlite_exporter_test.go`

### Changes Required
- Update `insertSpanQ` constant to use new column names
- Update all test queries to use new column names
- Update variable names from `instrumentationLib*` to `instrumentationScope*`

### Acceptance Criteria
- [ ] All references to "library" renamed to "scope"
- [ ] Code comments updated
- [ ] Tests pass

---

# Epic 5: Performance Improvements

**Priority: P2 - Medium**
**Estimated effort: 2-4 hours**

## Ticket 5.1: Prepare Statements Once, Reuse

**File:** `sqlite_exporter.go`
**Lines:** 179, 235, 260

### Problem
Currently prepares the same statement on every iteration, which is inefficient.

### Solution
Prepare statements once before the loops:
```go
spanStmt, err := tx.PrepareContext(ctx, insertSpanQ)
if err != nil {
    return fmt.Errorf("failed to prepare span insert: %w", err)
}
defer spanStmt.Close()

eventStmt, err := tx.PrepareContext(ctx, insertEventQ)
// ... etc
```

### Acceptance Criteria
- [ ] Each statement type prepared only once per ConsumeTraces call
- [ ] Benchmark shows performance improvement
- [ ] All tests pass

---

## Ticket 5.2: Consider JSONB Storage

**File:** `sqlite_exporter.go`, migrations

### Background
SQLite now supports JSONB which is more efficient than JSON text storage.

### Changes Required
1. Update INSERT queries to use `jsonb(?)` instead of `json(?)`
2. Update SELECT queries to use `json(column)` for retrieval
3. Consider migration for existing data (optional)

### Acceptance Criteria
- [ ] New data stored as JSONB
- [ ] Retrieval still returns proper JSON
- [ ] Performance benchmark shows improvement

---

# Epic 6: Code Quality Improvements

**Priority: P3 - Low**
**Estimated effort: 2-3 hours**

## Ticket 6.1: Improve Hash Function for Scopes

**File:** `internal/transform/span.go`
**Lines:** 161-167

### Problem
Current hash concatenates strings without separators, causing collisions:
```go
// "ab" + "" + "c" == "a" + "b" + "c"
h.Write([]byte(s.Name))
h.Write([]byte(s.SchemaURL))
h.Write([]byte(s.Version))
```

### Solution
Add null byte separator or use length-prefixed encoding.

### Acceptance Criteria
- [ ] Hash function is collision-resistant
- [ ] Test added for potential collision cases

---

## Ticket 6.2: Replace panic with Error Return

**File:** `internal/transform/span.go`
**Lines:** 68-69

### Problem
`panic("unreachable")` could be reached if SDK adds new status codes.

### Solution
Return an error or use a default case that logs and continues.

### Acceptance Criteria
- [ ] No panics in transform code
- [ ] Unknown status codes handled gracefully

---

## Ticket 6.3: Add Missing Test Coverage

**File:** `sqlite_exporter_test.go`

### Missing Coverage
- `dropped_events_count` and `dropped_links_count` fields not verified
- Shutdown edge cases not tested
- Error paths not fully tested

### Acceptance Criteria
- [ ] All span fields verified in tests
- [ ] Shutdown edge cases covered
- [ ] Error handling tested

---

# Epic 7: Project Visibility & Naming

**Priority: P3 - Low**
**Estimated effort: 1-2 hours**

## Ticket 7.1: Consider Repository Rename for Discoverability

### Current State
- Go module: `go.wperron.io/sqliteexporter`
- Package: `sqliteexporter`
- GitHub repo: `wperron/sqliteexporter`

### Analysis
The current name `sqliteexporter` follows the official OTEL collector-contrib pattern exactly (e.g., `clickhouseexporter`, `cassandraexporter`). This is the correct convention.

### Options for Better Discoverability
1. **Keep as-is** (Recommended) - Follows official pattern
2. **Rename GitHub repo** to `otel-sqlite-exporter` for SEO while keeping package name
3. **Add more keywords to README** for search visibility

### Recommendation
Keep the current naming. It matches the official OTEL collector-contrib pattern perfectly. Instead:
- [ ] Improve README with more keywords (OpenTelemetry, OTEL, traces, SQLite)
- [ ] Add to OpenTelemetry Registry
- [ ] Add badges for visibility

---

## Ticket 7.2: Improve README for Visibility

**File:** `README.md`

### Changes Suggested
1. Add clear OpenTelemetry branding at top
2. Add badges (Go version, build status, OpenTelemetry compatibility)
3. Add keywords section for search engines
4. Clarify dual-use (Collector component + SDK exporter)
5. Add comparison with other storage backends

### Acceptance Criteria
- [ ] README clearly identifies as OTEL component
- [ ] Installation instructions for both use cases
- [ ] Searchable keywords present

---

# Implementation Priority Order

## Phase 1: Immediate (Week 1)
1. Epic 1: Critical Bug Fixes (all tickets)
2. Epic 2: Security Updates (all tickets)

## Phase 2: High Priority (Week 2)
3. Epic 3: OTEL Collector API Update (all tickets)

## Phase 3: Medium Priority (Week 3-4)
4. Epic 4: Semantic Convention Updates
5. Epic 5: Performance Improvements

## Phase 4: Low Priority (As time permits)
6. Epic 6: Code Quality Improvements
7. Epic 7: Project Visibility

---

# Version Planning

## v0.2.0 - Security & Bug Fixes
- Epic 1: Critical Bug Fixes
- Epic 2: Dependency Updates

## v0.3.0 - OTEL Compatibility
- Epic 3: OTEL Collector API Update
- Epic 4: Semantic Convention Updates

## v0.4.0 - Performance & Quality
- Epic 5: Performance Improvements
- Epic 6: Code Quality Improvements
- Epic 7: Project Visibility
