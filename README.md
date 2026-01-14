# SQLite Exporter for OpenTelemetry

[![OpenTelemetry](https://img.shields.io/badge/OpenTelemetry-compatible-blueviolet)](https://opentelemetry.io)
[![Go Version](https://img.shields.io/badge/Go-1.24+-blue)](https://golang.org)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

**sqliteexporter** is a dual-mode [OpenTelemetry](https://opentelemetry.io) exporter for SQLite that works both as an [OpenTelemetry Collector](https://opentelemetry.io/docs/collector/) exporter component and as an embedded [OpenTelemetry Go SDK](https://opentelemetry.io/docs/instrumentation/go/) SpanExporter.

Store OpenTelemetry traces directly in SQLite for local development, edge deployments, embedded systems, or as a lightweight alternative to managed backends.

> **Note:** This is an alpha release. Tables and column names may change in the future. [golang-migrate](https://pkg.go.dev/github.com/golang-migrate/migrate/v4) is used to manage updates to the database schema.

## Use Cases

**When to use sqliteexporter:**
- **Local Development:** Capture traces during development without external services
- **Edge Deployments:** Store observability data on resource-constrained edge devices
- **Embedded Systems:** Integrated telemetry for embedded Go applications
- **Testing & Debugging:** Query traces with SQL for detailed analysis
- **Data Retention:** Keep historical trace data in a queryable local database

**Compared to other backends:**
| Scenario | SQLite | Jaeger | Datadog | Cloud |
|----------|--------|--------|---------|-------|
| Local dev | ✅ Excellent | OK | No | No |
| Edge/IoT | ✅ Excellent | OK | No | No |
| Embedded SDK | ✅ Excellent | No | No | No |
| Query traces with SQL | ✅ Yes | No | No | Limited |
| Zero setup | ✅ Yes | No | No | No |

## Installation

### As an OpenTelemetry Collector Exporter

Add to your OpenTelemetry Collector configuration:

```yaml
exporters:
  sqlite:
    path: /var/lib/otel/traces.db

service:
  pipelines:
    traces:
      exporters:
        - sqlite
```

### As an OpenTelemetry Go SDK Exporter

```go
import "go.wperron.io/sqliteexporter"

exporter, err := sqliteexporter.NewSqliteSDKTraceExporter("traces.db")
if err != nil {
    log.Fatal(err)
}

tracerProvider := sdktrace.NewTracerProvider(
    sdktrace.WithBatcher(exporter),
)
```

## Configuration Options

* `path` [no default]: Path to the SQLite database file. If the file does not
  exist, it will be created on startup.

## Example

```yaml
exporters:
  sqlite:
    path: local.db
```

## Schema

This exporter creates 3 tables to store OpenTelemetry trace data:

### `spans` table
Core span data with inlined Resource and Instrumentation Scope attributes.

**Key columns:** `span_id`, `trace_id`, `parent_span_id`, `service_name`, `span_name`, `start_time`, `end_time`, `status_code`, `attributes` (JSON), `resource_attributes` (JSON), `instrumentation_scope_name`, `instrumentation_scope_version`

### `events` table
Span events with foreign key relationship to spans.

**Key columns:** `span_id`, `timestamp`, `event_name`, `attributes` (JSON)

### `links` table
Span-to-span relationships and causality.

**Key columns:** `span_id`, `parent_span_id`, `trace_id`, `attributes` (JSON)

### Query Examples

Query all spans for a service:
```sql
SELECT span_name, duration_ms, status_code
FROM spans
WHERE service_name = 'my-service'
ORDER BY start_time DESC;
```

Query span attributes with JSON operators:
```sql
SELECT span_name, json_extract(attributes, '$.http.method') as method
FROM spans
WHERE json_extract(attributes, '$.http.status') = 500;
```

## Advanced Features

### JSON Storage
Attributes are stored as JSON-encoded strings and can be queried using SQLite's [JSON functions and operators](https://www.sqlite.org/json1.html). This enables powerful queries across OpenTelemetry semantic conventions.

### JSONB Support (Future)
SQLite recently added [support for the JSONB data type](https://sqlite.org/draft/jsonb.html), which improves performance on JSON-encoded data. This will be supported in a future release.
