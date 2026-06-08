# Zher Platform — Architecture Overview

**Document type:** Architecture Decision Record + System Design  
**Status:** Baseline — v1.0  
**Scope:** All services, infrastructure, and cross-cutting concerns

---

## 1. System Context

Zher is an environmental intelligence platform for Kazakhstan. It ingests live data from multiple external sources (Kazhydromet, AQICN, USGS, NASA FIRMS, Copernicus, data.egov.kz), processes it through a distributed event-driven pipeline, detects anomalies, and exposes a unified API and real-time dashboard.

The system is designed around one core principle: **each concern is a service boundary**. Ingestion is not processing. Processing is not querying. Querying is not alerting. Each service owns its domain completely and communicates exclusively through Kafka topics or well-defined REST/gRPC contracts.

---

## 2. Architecture Style

**Event-driven microservices** with a shared message bus (Kafka) as the system's spine.

Services do not call each other directly at runtime except for the API Gateway routing to downstream query services. All data flow — ingestion → processing → storage → detection → alerting — is asynchronous and mediated by Kafka topics.

This means:
- Services can fail, restart, or be redeployed independently without data loss (Kafka retains messages)
- New consumers can be added to any topic without modifying producers
- The system is observable at every stage — Kafka topic lag is a first-class metric

---

## 3. Service Inventory

The platform consists of **7 backend services**, **1 Python sidecar**, and **1 frontend application**.

```
┌─────────────────────────────────────────────────────────────────────┐
│                        ZHER PLATFORM                                 │
│                                                                       │
│  ┌──────────────────┐   Kafka    ┌──────────────────┐               │
│  │  zher-ingestion  │──────────► │ zher-processing  │               │
│  │  (Spring Boot)   │            │  (Spring Boot)   │               │
│  └──────────────────┘            └────────┬─────────┘               │
│                                           │                           │
│                              ┌────────────▼────────────┐            │
│                              │   TimescaleDB+PostGIS    │            │
│                              │      (PostgreSQL 16)     │            │
│                              └────────────┬────────────┘            │
│                                           │                           │
│  ┌──────────────────┐            ┌────────▼─────────┐               │
│  │ zher-anomaly     │◄──Kafka────│  zher-query      │               │
│  │  (Python)        │            │  (Spring Boot)   │               │
│  └────────┬─────────┘            └────────┬─────────┘               │
│           │ Kafka                          │                           │
│  ┌────────▼─────────┐            ┌────────▼─────────┐               │
│  │  zher-alert      │──Redis──►  │  zher-gateway    │               │
│  │  (Spring Boot)   │  Pub/Sub   │  (Spring Boot)   │               │
│  └──────────────────┘            └────────┬─────────┘               │
│                                           │                           │
│  ┌──────────────────┐            ┌────────▼─────────┐               │
│  │  zher-notifier   │            │  zher-frontend   │               │
│  │  (Spring Boot)   │            │    (React)       │               │
│  └──────────────────┘            └──────────────────┘               │
└─────────────────────────────────────────────────────────────────────┘
```

---

## 4. Service Descriptions

### 4.1 zher-ingestion
**Language:** Java 21 / Spring Boot 3  
**Responsibility:** Poll external data sources on schedules, publish raw events to Kafka. Nothing else.  
**Owns:** External API clients, rate limit state (Redis), raw event schema  
**Does not:** Transform data, write to PostgreSQL, make decisions

One adapter class per data source. Each adapter is independently schedulable and independently disableable via configuration. If the AQICN API is down, only the AQICN adapter fails — everything else continues.

Key design: adapters publish to `raw.*` topics with the exact response from the external source (lightly validated, not transformed). The ingestion service is intentionally dumb.

Adapters:
- `AqicnAdapter` — air quality for KZ cities via AQICN API
- `UsgsAdapter` — earthquake events for Central Asia via USGS API
- `FirmsAdapter` — active fire hotspots via NASA FIRMS API
- `KazhydrometAdapter` — weather + air quality via Kazhydromet web scraping
- `CopernicusAdapter` — satellite vegetation/dust index via Copernicus Data Space API
- `EgovAdapter` — environmental datasets via data.egov.kz open data API

---

### 4.2 zher-processing
**Language:** Java 21 / Spring Boot 3  
**Responsibility:** Consume raw Kafka events, normalize into unified `ObservationEvent` schema, enrich with metadata, write to TimescaleDB.  
**Owns:** Domain model, normalization logic, TimescaleDB writes, Flyway migrations  
**Does not:** Serve queries, evaluate alerts, detect anomalies

This is the most domain-rich service. It understands what a Kazhydromet weather reading looks like vs. a USGS earthquake record vs. an AQICN PM2.5 reading, and normalizes all of them into the same `ObservationEvent` structure.

Enrichment performed here:
- Reverse geocoding coordinates → Kazakhstan administrative region (using PostGIS lookup against preloaded region polygons)
- Computing AQI from raw pollutant values using Kazakhstan national standard
- Attaching data source metadata, ingestion timestamps, quality flags

Writes to two tables: `observations` (hypertable) for all normalized events, and `raw_events` (JSONB column) for the original payload — always keep the raw data.

---

### 4.3 zher-query
**Language:** Java 21 / Spring Boot 3  
**Responsibility:** Serve all read operations over observation data. Time-series queries, geospatial queries, aggregations, regional summaries.  
**Owns:** Query logic, Redis cache management, read models  
**Does not:** Write observation data, evaluate alerts

Completely read-only from TimescaleDB's perspective. All writes go through `zher-processing`. This is the CQRS split — Command (processing) and Query (this service) are separated.

Exposes internal REST endpoints consumed by `zher-gateway`. Not publicly accessible directly.

Cache strategy:
- Hot observation feeds: 10-second TTL
- Regional summaries: 5-minute TTL
- Historical aggregates backed by TimescaleDB continuous aggregates: 1-hour TTL

---

### 4.4 zher-anomaly
**Language:** Python 3.11 / FastAPI  
**Responsibility:** Consume processed observation events from Kafka, apply statistical and ML models, publish anomaly signals back to Kafka.  
**Owns:** Detection models, model state, anomaly scoring logic  
**Does not:** Store observations, serve public API requests

Runs as a Python process alongside the Java services. Subscribes to `processed.observations` topic. Maintains rolling statistical baselines in memory (backed by Redis for persistence across restarts). Publishes to `signals.anomaly` topic when a detection threshold is crossed.

Detection models (Phase 5):
- Air quality: Z-score over rolling 7-day baseline, seasonality-adjusted per station per hour-of-week
- Seismic: DBSCAN spatial-temporal clustering for earthquake swarm detection
- Fire: hotspot expansion rate vs. seasonal norm
- Dust storm: Aral Sea dust source index + downstream wind vector correlation

---

### 4.5 zher-alert
**Language:** Java 21 / Spring Boot 3  
**Responsibility:** Consume anomaly signals, evaluate configurable alert rules, persist triggered alerts, publish to Redis Pub/Sub for live delivery.  
**Owns:** Alert rules, alert persistence (PostgreSQL `alerts` table), Redis Pub/Sub publishing  
**Does not:** Detect anomalies (that's `zher-anomaly`), deliver to users directly

Alert rules are configurable at runtime (stored in PostgreSQL, cached in Redis). Example rules:
- "AQI > 150 in Almaty for 3 consecutive observations → trigger HIGH alert"
- "Seismic cluster detected in Almaty oblast → trigger CRITICAL alert"
- "Fire hotspot expansion rate > 200% of seasonal norm → trigger WARNING"

When a rule fires, the alert is persisted to the `alerts` table and published to Redis Pub/Sub channel `alerts:{region}:{type}`.

---

### 4.6 zher-notifier
**Language:** Java 21 / Spring Boot 3  
**Responsibility:** Subscribe to Redis Pub/Sub alert channels, deliver alerts to registered endpoints (webhook, email in future phases).  
**Owns:** Delivery channel integrations, delivery receipts, retry logic  
**Does not:** Evaluate alert rules, serve API requests

Initially delivers via WebSocket push (subscribed through `zher-gateway`). Designed to be extended with email (via SMTP), Telegram Bot API, or webhook delivery without touching any other service.

---

### 4.7 zher-gateway
**Language:** Java 21 / Spring Cloud Gateway  
**Responsibility:** Single entry point for all external HTTP and WebSocket traffic. Routes to downstream services, handles authentication (JWT), rate limiting, CORS.  
**Owns:** Routing config, JWT validation, rate limiting (Redis), CORS policy  
**Does not:** Contain business logic

All public traffic enters through port 8080 on this service. Routes:
- `GET /api/v1/observations/**` → `zher-query`
- `GET /api/v1/alerts/**` → `zher-alert`
- `GET /api/v1/stats/**` → `zher-query`
- `WS /ws/alerts` → `zher-notifier`

Rate limiting per IP via Redis token bucket. JWT validation on all protected endpoints.

---

### 4.8 zher-frontend
**Language:** TypeScript / React 18  
**Responsibility:** Dashboard UI — Kazakhstan map, observation feeds, alert panel, time-series charts.  
**Communicates with:** `zher-gateway` exclusively (REST + WebSocket)

---

## 5. Communication Patterns

### 5.1 Kafka (async, data flow)
All observation data flows through Kafka. No service writes directly to another service's database.

### 5.2 REST (sync, query)
`zher-gateway` calls `zher-query` and `zher-alert` synchronously for read operations. These calls are fast (Redis-cached) and idempotent.

### 5.3 Redis Pub/Sub (async, live delivery)
`zher-alert` publishes triggered alerts to Redis channels. `zher-notifier` subscribes and delivers to connected WebSocket clients. This decouples alert evaluation from delivery.

### 5.4 No direct service-to-service DB access
Every service owns its own tables. `zher-processing` writes to `observations`. `zher-query` reads from `observations`. `zher-alert` writes and reads from `alerts`. No service touches another service's tables.

---

## 6. Data Flow — End to End

```
1. zher-ingestion: polls AQICN API every 15 min
        │
        │ publishes to Kafka: raw.air_quality
        ▼
2. zher-processing: consumes raw.air_quality
   - validates schema
   - normalizes to ObservationEvent
   - enriches (region lookup via PostGIS, AQI computation)
   - writes to TimescaleDB observations hypertable
   - publishes to Kafka: processed.observations
        │
        ├──────────────────────────────────────────────────┐
        ▼                                                  ▼
3. zher-anomaly: consumes processed.observations   zher-query: reads from TimescaleDB
   - updates rolling baselines                     - serves REST API responses
   - runs detection models                         - caches in Redis
   - publishes to Kafka: signals.anomaly
        │
        ▼
4. zher-alert: consumes signals.anomaly
   - evaluates configured alert rules
   - persists triggered alerts to PostgreSQL
   - publishes to Redis Pub/Sub: alerts:almaty:air_quality
        │
        ▼
5. zher-notifier: subscribes to Redis Pub/Sub
   - pushes to connected WebSocket clients via zher-gateway
        │
        ▼
6. zher-frontend: receives WebSocket alert
   - updates alert panel
   - refreshes affected map layer
```

---

## 7. Cross-Cutting Concerns

### Observability
Every Spring Boot service exposes `/actuator/health`, `/actuator/metrics`, and `/actuator/prometheus`. Micrometer is configured in each service. A shared Grafana instance (in Docker Compose) scrapes all Prometheus endpoints.

Key metrics per service:
- `zher-ingestion`: ingestion rate per adapter, API error rate, Kafka publish latency
- `zher-processing`: consumer lag, normalization error rate, enrichment duration
- `zher-query`: request rate, cache hit ratio, query duration by endpoint
- `zher-anomaly`: detection rate, model evaluation latency, false positive rate (manual)
- `zher-alert`: alert trigger rate by type, delivery latency

### Configuration Management
All services use Spring Boot's `application.yml` with environment variable overrides. No hardcoded values. Secrets (API keys, DB passwords) are injected via environment variables and never committed to Git. A `.env.example` file documents all required variables.

### Logging
All services use SLF4J + Logback. Structured JSON logging in production profiles. Correlation IDs propagated through Kafka message headers and HTTP headers for request tracing across services.

### Error Handling
- Ingestion adapters: exponential backoff with jitter on external API failures; dead-letter topic `dlq.ingestion` for undeliverable messages
- Processing consumers: retry 3 times, then route to `dlq.processing`; DLQ messages are alerted on
- Query service: circuit breaker (Resilience4j) on TimescaleDB calls; returns cached data if DB is unavailable

### Maven Parent POM
All Java services share a parent `pom.xml` at the root of the repository that manages:
- Java version (21)
- Spring Boot version (3.x)
- Dependency versions (no version drift between services)
- Common plugins (compiler, checkstyle, surefire)
- Common test dependencies (JUnit 5, Testcontainers, Mockito)

---

## 8. Technology Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Build tool | Maven (multi-module) | Explicit dependency management, wide Spring Boot tooling support, you know it |
| Java version | 21 | Virtual threads (Loom) for I/O-heavy ingestion; records for DTOs; pattern matching |
| Message broker | Apache Kafka | Durable, replayable, handles backpressure; exactly what this data volume needs |
| Primary database | PostgreSQL 16 | Advanced: partitioning, JSONB, PostGIS, TimescaleDB all in one engine |
| Time-series | TimescaleDB extension | Hypertables + continuous aggregates without leaving PostgreSQL |
| Geospatial | PostGIS extension | ST_ functions, GIST indexes, region polygon lookups — all in the same DB |
| Cache / Pub/Sub | Redis 7 | Dual role: caching + alert delivery; token bucket rate limiting |
| API Gateway | Spring Cloud Gateway | Native Spring, reactive, good WebSocket support |
| Anomaly detection | Python / FastAPI | scikit-learn, statsmodels ecosystem; polyglot boundary is clean here |
| Frontend | React 18 + Mapbox GL | Mapbox has the best Kazakhstan coverage of any mapping SDK |
| Container orchestration | Docker Compose (local) | Right tool for local dev; Kubernetes is future scope |
| Observability | Micrometer + Prometheus + Grafana | Standard Spring Boot observability stack |

---

## 9. What This Architecture Is Not

- It is not over-engineered for the current phase. Services start simple — a few classes each — and grow as the domain demands.
- It is not a distributed monolith. Services communicate through Kafka and defined contracts, not shared databases or direct internal calls.
- It is not premature optimization. TimescaleDB continuous aggregates and Redis caching are added when query patterns are known, not speculatively.
