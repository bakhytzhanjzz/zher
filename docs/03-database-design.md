# Zher Platform — Database Design

**Document type:** Technical Reference  
**Status:** Baseline — v1.0  
**Scope:** PostgreSQL schema, TimescaleDB hypertables, PostGIS configuration, Flyway migrations

---

## 1. Database Engine

**PostgreSQL 16** with two extensions:
- **TimescaleDB** — converts time-series tables into hypertables, enables continuous aggregates and automated data lifecycle policies
- **PostGIS** — adds geometry column types, spatial indexes (GIST), and the `ST_` function library for geospatial queries

Both extensions are bundled in the `timescale/timescaledb-ha:pg16-latest` Docker image. No manual installation.

Enable extensions on first migration:

```sql
CREATE EXTENSION IF NOT EXISTS timescaledb;
CREATE EXTENSION IF NOT EXISTS postgis;
```

---

## 2. Schema Overview

```
┌─────────────────────┐     ┌─────────────────────┐
│    observations     │     │    raw_events        │
│    (hypertable)     │     │    (JSONB store)     │
│                     │     │                      │
│  observation_id     │     │  raw_event_id        │
│  observation_type   │     │  source              │
│  data_source        │     │  source_type         │
│  observed_at (PK+)  │     │  ingested_at         │
│  region_id (FK)     │     │  payload (JSONB)     │
│  location (geometry)│     │  processed BOOL      │
│  measurements(JSONB)│     └─────────────────────┘
│  severity           │
│  quality_flag       │     ┌─────────────────────┐
│  metadata (JSONB)   │     │    regions           │
└─────────────────────┘     │                      │
                             │  region_id           │
┌─────────────────────┐     │  region_code         │
│    alerts           │     │  region_name_kz      │
│                     │     │  region_name_ru      │
│  alert_id           │     │  region_name_en      │
│  signal_id          │     │  region_type         │
│  alert_type         │     │  boundary (geometry) │
│  severity           │     └─────────────────────┘
│  region_id (FK)     │
│  triggered_at       │     ┌─────────────────────┐
│  resolved_at        │     │    alert_rules       │
│  status             │     │                      │
│  context (JSONB)    │     │  rule_id             │
└─────────────────────┘     │  rule_name           │
                             │  observation_type    │
                             │  condition (JSONB)   │
                             │  severity            │
                             │  enabled BOOL        │
                             │  region_code         │
                             └─────────────────────┘
```

---

## 3. Table Definitions

### 3.1 observations (TimescaleDB hypertable)

```sql
CREATE TABLE observations (
    observation_id      UUID            NOT NULL DEFAULT gen_random_uuid(),
    source_event_id     UUID            NOT NULL,
    observation_type    VARCHAR(32)     NOT NULL,
    data_source         VARCHAR(32)     NOT NULL,
    observed_at         TIMESTAMPTZ     NOT NULL,
    processed_at        TIMESTAMPTZ     NOT NULL DEFAULT NOW(),

    region_id           INTEGER         REFERENCES regions(region_id),
    city_name           VARCHAR(128),
    location            GEOMETRY(Point, 4326),

    measurements        JSONB           NOT NULL DEFAULT '{}',
    severity            VARCHAR(16),
    quality_flag        VARCHAR(16)     NOT NULL DEFAULT 'GOOD',
    metadata            JSONB           DEFAULT '{}',

    CONSTRAINT pk_observations PRIMARY KEY (observation_id, observed_at)
);

-- Convert to TimescaleDB hypertable, partitioned by observed_at, 1-week chunks
SELECT create_hypertable('observations', 'observed_at', chunk_time_interval => INTERVAL '1 week');

-- Spatial index for geospatial queries
CREATE INDEX idx_observations_location ON observations USING GIST (location);

-- Composite index for common query patterns
CREATE INDEX idx_observations_type_source ON observations (observation_type, data_source, observed_at DESC);
CREATE INDEX idx_observations_region ON observations (region_id, observed_at DESC);

-- GIN index for JSONB measurements queries
CREATE INDEX idx_observations_measurements ON observations USING GIN (measurements);
```

**Why JSONB for measurements?** Observation types have different measurement fields — an air quality reading has `pm25`, `pm10`, `aqi`; a seismic event has `magnitude`, `depth`; a weather station has `temperature`, `humidity`, `wind_speed`. Rather than a wide sparse table with 30 nullable columns, or a separate table per type, JSONB allows each observation to carry exactly its own measurements. Querying specific fields is still fast via GIN index.

---

### 3.2 TimescaleDB Continuous Aggregates

Pre-computed materializations that update automatically as new data arrives. Queries over these views are near-instant regardless of underlying row count.

```sql
-- Hourly air quality summary per city
CREATE MATERIALIZED VIEW aqi_hourly_by_city
WITH (timescaledb.continuous) AS
SELECT
    time_bucket('1 hour', observed_at)  AS bucket,
    city_name,
    data_source,
    AVG((measurements->>'aqi')::numeric)        AS avg_aqi,
    MAX((measurements->>'aqi')::numeric)        AS max_aqi,
    AVG((measurements->>'pm25')::numeric)       AS avg_pm25,
    COUNT(*)                                    AS reading_count
FROM observations
WHERE observation_type = 'AIR_QUALITY'
  AND quality_flag != 'BAD'
GROUP BY bucket, city_name, data_source;

-- Refresh policy: update every 15 minutes, covering last 2 hours
SELECT add_continuous_aggregate_policy('aqi_hourly_by_city',
    start_offset => INTERVAL '2 hours',
    end_offset   => INTERVAL '15 minutes',
    schedule_interval => INTERVAL '15 minutes');


-- Daily seismic summary per region
CREATE MATERIALIZED VIEW seismic_daily_by_region
WITH (timescaledb.continuous) AS
SELECT
    time_bucket('1 day', observed_at)               AS bucket,
    region_id,
    COUNT(*)                                         AS event_count,
    MAX((measurements->>'magnitude')::numeric)       AS max_magnitude,
    AVG((measurements->>'magnitude')::numeric)       AS avg_magnitude,
    AVG((measurements->>'depth')::numeric)           AS avg_depth_km
FROM observations
WHERE observation_type = 'SEISMIC'
GROUP BY bucket, region_id;

SELECT add_continuous_aggregate_policy('seismic_daily_by_region',
    start_offset => INTERVAL '3 days',
    end_offset   => INTERVAL '1 hour',
    schedule_interval => INTERVAL '1 hour');
```

---

### 3.3 TimescaleDB Compression & Retention

```sql
-- Enable compression on observations older than 30 days
ALTER TABLE observations SET (
    timescaledb.compress,
    timescaledb.compress_segmentby = 'observation_type, region_id',
    timescaledb.compress_orderby = 'observed_at DESC'
);

SELECT add_compression_policy('observations', INTERVAL '30 days');

-- Drop raw observation data older than 1 year
-- (continuous aggregates retain summarized data indefinitely)
SELECT add_retention_policy('observations', INTERVAL '1 year');
```

---

### 3.4 raw_events

```sql
CREATE TABLE raw_events (
    raw_event_id    UUID            NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    source          VARCHAR(32)     NOT NULL,
    source_type     VARCHAR(32)     NOT NULL,
    ingested_at     TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
    payload         JSONB           NOT NULL,
    processed       BOOLEAN         NOT NULL DEFAULT FALSE,
    processing_error TEXT
);

CREATE INDEX idx_raw_events_source_ingested ON raw_events (source, ingested_at DESC);
CREATE INDEX idx_raw_events_unprocessed ON raw_events (ingested_at) WHERE processed = FALSE;
CREATE INDEX idx_raw_events_payload ON raw_events USING GIN (payload);
```

Raw events are retained for 7 days. They exist for debugging and reprocessing — if a processing bug is discovered and fixed, raw events can be replayed from this table.

---

### 3.5 regions

```sql
CREATE TABLE regions (
    region_id       SERIAL          PRIMARY KEY,
    region_code     VARCHAR(8)      NOT NULL UNIQUE,
    region_name_kz  VARCHAR(128)    NOT NULL,
    region_name_ru  VARCHAR(128)    NOT NULL,
    region_name_en  VARCHAR(128)    NOT NULL,
    region_type     VARCHAR(32)     NOT NULL,  -- OBLAST | CITY | DISTRICT
    parent_code     VARCHAR(8)      REFERENCES regions(region_code),
    boundary        GEOMETRY(MultiPolygon, 4326),
    centroid        GEOMETRY(Point, 4326),
    population      INTEGER
);

CREATE INDEX idx_regions_boundary ON regions USING GIST (boundary);
CREATE INDEX idx_regions_centroid ON regions USING GIST (centroid);
```

Populated once via Flyway migration from GeoJSON source (Kazakhstan administrative boundaries from OpenStreetMap). Used by `zher-processing` for reverse geocoding:

```sql
-- "Which region does this coordinate fall in?"
SELECT region_id, region_name_en
FROM regions
WHERE ST_Contains(boundary, ST_SetSRID(ST_MakePoint(:lon, :lat), 4326))
  AND region_type = 'OBLAST'
LIMIT 1;
```

---

### 3.6 alerts

```sql
CREATE TABLE alerts (
    alert_id        UUID            NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    signal_id       UUID            NOT NULL,
    alert_type      VARCHAR(64)     NOT NULL,
    severity        VARCHAR(16)     NOT NULL,
    region_id       INTEGER         REFERENCES regions(region_id),
    triggered_at    TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
    resolved_at     TIMESTAMPTZ,
    status          VARCHAR(16)     NOT NULL DEFAULT 'ACTIVE',
    context         JSONB           NOT NULL DEFAULT '{}',
    description     TEXT
);

CREATE INDEX idx_alerts_region_triggered ON alerts (region_id, triggered_at DESC);
CREATE INDEX idx_alerts_status ON alerts (status) WHERE status = 'ACTIVE';
```

---

### 3.7 alert_rules

```sql
CREATE TABLE alert_rules (
    rule_id             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    rule_name           VARCHAR(128) NOT NULL,
    observation_type    VARCHAR(32) NOT NULL,
    region_code         VARCHAR(8),             -- NULL = applies to all regions
    condition           JSONB       NOT NULL,
    severity            VARCHAR(16) NOT NULL,
    cooldown_minutes    INTEGER     NOT NULL DEFAULT 60,
    enabled             BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

Example condition JSONB:
```json
{
  "metric": "aqi",
  "operator": "GT",
  "threshold": 150,
  "consecutive_readings": 3,
  "window_minutes": 60
}
```

---

## 4. Flyway Migration Strategy

Migrations are owned by `zher-processing` — it is the only service that writes to the `observations` table and owns the core schema. Each service that has its own tables manages its own Flyway configuration pointing to its own schema or migration directory.

```
zher-processing/
  src/main/resources/db/migration/
    V1__init_extensions.sql
    V2__create_regions.sql
    V3__create_raw_events.sql
    V4__create_observations.sql
    V5__create_hypertable.sql
    V6__create_continuous_aggregates.sql
    V7__seed_regions.sql          ← loads KZ region boundaries from GeoJSON

zher-alert/
  src/main/resources/db/migration/
    V1__create_alerts.sql
    V2__create_alert_rules.sql
    V3__seed_default_rules.sql
```

Rules:
- Never edit a committed migration file
- Never delete a migration file
- Breaking schema changes (column removal, type changes) require a multi-step migration: add new → migrate data → remove old
- All migrations are idempotent (`CREATE TABLE IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS`)

---

## 5. Connection Pooling

Each Spring Boot service uses HikariCP (Spring Boot default):

```yaml
spring:
  datasource:
    url: jdbc:postgresql://${DB_HOST:localhost}:5432/${DB_NAME:zher}
    username: ${DB_USER:zher}
    password: ${DB_PASS:zher}
    hikari:
      maximum-pool-size: 10
      minimum-idle: 2
      connection-timeout: 30000
      idle-timeout: 600000
      max-lifetime: 1800000
```

Total connections across all services (5 Java services × 10 max = 50 max connections). PostgreSQL default `max_connections` is 100 — comfortable headroom for local dev. Production would use PgBouncer.
