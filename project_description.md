# Zher — Kazakhstan Environmental Intelligence Platform

> *Zher (Жер) — the Kazakh word for "earth" and "land". The name carries both meanings intentionally.*

---

## What is this project?

Zher is a backend-heavy, event-driven data platform that continuously ingests live environmental and geophysical data from Kazakhstan's public institutions and internationally available sources, processes it through a distributed pipeline, detects meaningful signals and anomalies, and exposes a unified API with a real-time dashboard.

Kazakhstan has no such platform. The data exists — fragmented across government agencies, international monitoring networks, and NGO sensors — but there is no single intelligent system that brings it together, normalizes it, correlates events across domains, and surfaces it in a form that researchers, journalists, city officials, or citizens can actually use.

Zher is that system.

---

## Why Kazakhstan specifically?

Kazakhstan is not a country with minor environmental footnotes. It is home to several of the most significant ongoing ecological crises on the planet, and almost none of them have the kind of data infrastructure they deserve.

### The Aral Sea disaster
Once the fourth-largest lake in the world, the Aral Sea has shrunk by a factor of three over 60 years after Soviet irrigation projects diverted the Syr Darya and Amu Darya rivers. Its volume has decreased fifteenfold. The water level has fallen 29 metres. What remains is the Aralkum Desert — and tens of millions of tonnes of salt and toxic dust carried by wind across the region every year, contaminating soil, water, and air thousands of kilometres away. Infant mortality in the surrounding region approaches 10% compared to a 2.7% national rate. This is an ongoing, measurable, data-driven catastrophe with almost no public monitoring infrastructure.

### Almaty's air quality crisis
Almaty is one of the most polluted cities in Central Asia. It sits in a mountain basin that traps emissions from coal heating, car exhaust, and industrial output. Air quality data is collected by Kazhydromet and the US Embassy sensor network and is accessible through international APIs — but no Kazakhstani platform aggregates, analyzes, or alerts on it. Residents have no reliable way to query historical trends, correlate pollution spikes with weather events, or receive early warnings.

### Seismic risk
Kazakhstan sits on active fault lines, particularly in the south and southeast. Almaty has been destroyed by major earthquakes multiple times in its history. The Kazakhstan National Data Center (KNDC) operates a network of seismic stations under the International Monitoring System for nuclear test verification — stations that also record earthquake activity across Central Asia — but this data is not publicly accessible in any machine-readable form for developers to build on.

### The data problem
The institutions exist. The sensors exist. Kazhydromet operates 347 weather stations, 140 air quality monitoring posts across 45 cities, and publishes climate data going back to 1966. The KNDC processes seismic data continuously. The open data portal (data.egov.kz) has a public API. But none of it is unified, none of it is real-time in developer-friendly form, and there is no system that correlates across these domains — connecting an air quality spike to a wind pattern, or a flood event to a drought index upstream.

Zher fills that gap.

---

## What Zher actually does

Zher ingests data from every accessible Kazakhstani and international source relevant to Kazakhstan's environment, normalizes it into a unified schema, processes it through a real-time event-driven pipeline, runs anomaly detection, and exposes a clean API and dashboard.

Concretely, it answers questions like:

- *"What is the PM2.5 trend in Almaty over the last 90 days, broken down by district, correlated with wind speed and direction?"*
- *"Has there been abnormal seismic cluster activity in the Almaty region in the past 72 hours?"*
- *"Which regions of Kazakhstan are currently showing drought stress indicators above the seasonal baseline?"*
- *"What is the Aral Sea dust dispersion forecast for the next 48 hours based on current wind data?"*

These are not trivial questions. They are the questions that environmental scientists, public health researchers, emergency planners, and investigative journalists in Kazakhstan currently cannot answer without manually pulling data from multiple disconnected sources.

---

## Data Sources

| Source | What it provides | Format | Access |
|---|---|---|---|
| Kazhydromet | Weather observations from 347 stations nationwide, air quality from 140 posts in 45 cities, climate cadastre 1966–present | Web portal + scraping (no public REST API yet) | Free |
| AQICN / World Air Quality Index | Real-time PM2.5, PM10, AQI for Almaty and other KZ cities via Kazhydromet sensor network | REST API | Free tier |
| USGS Earthquake Hazards API | Global earthquake events including Central Asia, magnitude, depth, epicenter coordinates | REST API | Free |
| KNDC (Kazakhstan National Data Center) | Seismic station data for KZ territory under CTBTO monitoring | Research cooperation / FDSN protocol | Available on request |
| Open-Meteo | Free weather forecast and historical data with Central Asia coverage | REST API | Free |
| NASA FIRMS | Active fire and hotspot detection from satellite imagery — critical for steppe fires | REST API | Free |
| Copernicus/Sentinel (ESA) | Satellite imagery for Aral Sea basin monitoring, vegetation index, dust storm detection | REST API | Free |
| data.egov.kz | Kazakhstan government open data portal — environmental, geographic, administrative datasets | REST API | Free |
| OpenStreetMap / Nominatim | Kazakhstan administrative boundaries, city geocoding, region polygons | API | Free |

Note on Kazhydromet: the data portal at `meteo.kazhydromet.kz` publishes data publicly but without a documented REST API. Part of the engineering challenge — and a genuinely valuable contribution — is building a reliable ingestion adapter for this source, which no open project currently maintains properly.

---

## System Architecture

### High-Level Overview

```
External Sources (Kazhydromet, AQICN, USGS, NASA FIRMS, Copernicus, egov.kz)
        │
        ▼
  [Ingestion Service]          ← Spring Boot — one adapter per data source
        │                         Handles rate limits, retries, schema normalization
        ▼
  [Kafka Topics]               ← raw.air_quality / raw.seismic / raw.weather
        │                          raw.fires / raw.satellite / raw.egov
        ▼
  [Processing Service]         ← Spring Boot Kafka consumers
        │                         Normalization, enrichment, geospatial tagging
        │
        ├──► [PostgreSQL + TimescaleDB]   ← time-series observation storage
        │     + PostGIS extension          ← geospatial queries on all events
        │
        ├──► [Anomaly Detection Service]  ← Python microservice
        │     scikit-learn / statsmodels    ← seismic clustering, pollution spikes,
        │                                     fire spread pattern detection
        ▼
  [Alert Engine]               ← Spring Boot — evaluates configurable thresholds
        │                         "Almaty AQI > 150 for 3 consecutive hours"
        ├──► [Redis Pub/Sub]    ← live alert delivery to connected WebSocket clients
        │
        ▼
  [API Layer]                  ← Spring Boot REST + WebSocket
        │                         Pagination, geo queries, time-range filtering,
        │                         Redis caching for expensive aggregations
        ▼
  [Frontend Dashboard]         ← React + Mapbox GL JS
                                  Kazakhstan map, real-time feeds, alert panel
```

### Component Breakdown

#### Ingestion Service
A Spring Boot application with scheduled jobs polling external sources at appropriate intervals. Each data source has its own adapter — a dedicated class responsible for fetching, validating, and publishing raw data to Kafka without transformation. This separation is intentional: ingestion is dumb. It just moves data in. Processing is where intelligence lives.

Key engineering challenges:
- Kazhydromet has no public REST API — the adapter must scrape structured data from their web portal reliably. This requires resilient HTTP handling, change detection, and graceful degradation.
- Rate limit management across multiple APIs tracked in Redis (token bucket pattern)
- Schema heterogeneity — a USGS earthquake event and a Kazhydromet air quality reading are completely different shapes that must be routed to the right downstream consumers

#### Kafka Topics and Event Design
Topics are organized by domain and processing stage:

- `raw.air_quality` — unprocessed air quality readings as ingested
- `raw.seismic` — unprocessed earthquake and seismic event data
- `raw.weather` — unprocessed weather station observations
- `raw.fires` — NASA FIRMS fire detection events
- `raw.satellite` — Copernicus imagery metadata and vegetation/dust indices
- `processed.observations` — normalized, enriched, geospatially tagged events
- `alerts.triggered` — anomaly alerts ready for delivery

The compacted `processed.observations` topic is the single source of truth for the entire system. Anything downstream — the database, the anomaly detector, future consumers — reads from it. This is the key architectural lesson Kafka teaches: build one clean stream, then fan out.

#### Processing Service
Consumes from raw topics, applies domain-specific normalization to produce `ObservationEvent` objects with a unified schema, enriches with metadata (reverse-geocoding coordinates to Kazakhstan administrative regions using PostGIS, computing AQI from raw pollutant values using Kazakhstani standards), and writes to TimescaleDB.

All events are stored with PostGIS geometry columns. This enables spatial queries like "all air quality measurements within 50km of Almaty city centre" or "all seismic events in the Almaty oblast since 2020."

#### TimescaleDB
PostgreSQL with the TimescaleDB extension. This is the core storage layer for all time-series observation data.

What you will actually configure and use:
- **Hypertables** — the `observations` table partitioned by time automatically by TimescaleDB
- **Continuous aggregates** — materialized views that update automatically as new data arrives; enables queries like "hourly average PM2.5 per city for the last 6 months" at near-instant speed without scanning billions of rows
- **Data retention policies** — raw sensor readings compressed and downsampled after 90 days; aggregates retained indefinitely
- **PostGIS spatial indexes** — GIST indexes on geometry columns for fast geospatial queries
- **Compression** — TimescaleDB columnar compression on older chunks to minimize storage

This is advanced PostgreSQL usage. Most developers at any level have not worked with hypertables, continuous aggregates, or integrated PostGIS into a production data model. These will be genuine talking points in technical interviews.

#### Anomaly Detection Service
A Python FastAPI microservice that consumes from the `processed.observations` Kafka topic and applies statistical and ML models to detect anomalous events:

- **Air quality spike detection** — Z-score over rolling 7-day baseline per station; flags readings more than 3σ above normal for that station at that hour of the week (time-of-day seasonality matters)
- **Seismic cluster detection** — DBSCAN clustering on earthquake epicenters and timestamps; flags abnormal spatial-temporal clustering that precedes larger events historically
- **Fire spread rate anomaly** — flags NASA FIRMS hotspot expansion rates beyond seasonal norms for a given region
- **Dust storm propagation** — correlates Aral Sea dust source index (derived from Copernicus vegetation/bare soil data) with downstream wind vectors to flag high-risk dispersion days

Results are published back to Kafka on the `alerts.triggered` topic. The Spring Boot Alert Engine subscribes to this topic and evaluates configurable rules before delivering to Redis Pub/Sub.

The models do not need to be sophisticated. A well-engineered Z-score implementation with proper seasonality handling is more valuable than a neural network that nobody can explain. The architecture around the models is what matters.

#### API Layer
A Spring Boot REST API with the following surface:

- `GET /api/v1/observations` — paginated, filterable time-series query; supports time range, observation type, region, severity
- `GET /api/v1/observations/geo` — geospatial query; events within a radius of a coordinate, or within a named administrative region
- `GET /api/v1/regions/{region}/summary` — aggregated environmental health summary for a Kazakhstan region; served from Redis cache
- `GET /api/v1/alerts` — recent and active anomaly alerts, filterable by type and region
- `GET /api/v1/stats/timeseries` — time-bucketed aggregate data for charting; backed by TimescaleDB continuous aggregates
- `WebSocket /ws/alerts` — live alert stream; clients subscribe to region + type filters

All endpoints follow consistent pagination (cursor-based), filtering syntax, and error contracts. Full OpenAPI documentation. Redis caching with TTL tuned per endpoint — live alert feed has 10-second TTL, regional summaries have 5-minute TTL, historical aggregates have 1-hour TTL.

#### Frontend Dashboard
A React application. Two primary views:

1. **Kazakhstan map** — Mapbox GL JS rendering observation density heatmaps, active fire markers, seismic event circles sized by magnitude, air quality station dots colored by AQI. Real-time updates via WebSocket when alerts trigger.
2. **Regional detail panel** — selecting a region shows time-series charts of air quality, weather, and seismic activity over configurable windows. Trend lines. Anomaly markers.

The frontend is intentionally not the focus. It exists to make the system tangible and to produce the screenshots that go in the README. The backend is the project.

---

## Technology Stack

| Technology | Role | Why it earns its place |
|---|---|---|
| Java 21 + Spring Boot 3 | Core services | Your primary expertise; use virtual threads for I/O-heavy ingestion |
| PostgreSQL 16 | Primary store | Advanced: partitioning, JSONB for raw event storage, window functions |
| TimescaleDB | Time-series extension | Hypertables, continuous aggregates, compression — genuinely rare on KZ developer resumes |
| PostGIS | Geospatial extension | Spatial indexing, geographic queries on all observation events |
| Apache Kafka | Event bus | Decouples ingestion from processing; enables replay of historical events |
| Redis 7 | Caching + pub/sub + rate limiting | Three distinct use cases, all justified |
| Python + FastAPI | Anomaly detection sidecar | Polyglot architecture; Python's scientific ecosystem (scikit-learn, statsmodels) |
| React 18 | Frontend | Dashboard and map visualization |
| Mapbox GL JS | Interactive Kazakhstan map | The visual centerpiece of the portfolio |
| Docker Compose | Local orchestration | Full reproducible stack; one command to run everything |
| Micrometer + Grafana | Observability | Production-readiness signal that most portfolio projects lack |

---

## What You Will Actually Learn

### Distributed Systems
- Kafka topic and consumer group design for real use cases
- Building idempotent consumers that survive reprocessing and failure
- Backpressure and consumer lag management under ingestion spikes
- The difference between at-least-once and exactly-once delivery in practice

### Advanced PostgreSQL
- TimescaleDB hypertable design — how time partitioning actually works
- Continuous aggregates — how to pre-compute expensive time-series queries
- PostGIS geometry types, GIST spatial indexes, and ST_ function queries
- Window functions for trend analysis and rolling baselines
- Partitioning and compression strategies for long-term time-series data

### API Engineering
- REST API design beyond CRUD: cursor pagination, complex filtering, versioning
- WebSocket integration for real-time alert delivery
- Redis caching strategy — TTL design, cache invalidation, avoiding thundering herd
- Rate limiting with Redis token bucket
- OpenAPI documentation as a first-class deliverable

### System Design
- Separating ingestion, processing, and serving layers — why this matters
- Designing for partial failure: what happens when Kazhydromet's portal is unreachable?
- Schema evolution: how do you add a new data source without breaking existing consumers?
- Polyglot persistence: PostgreSQL, Redis, and Kafka each solve a different problem

### Real-World Data Engineering
- Building scrapers and adapters for sources without proper APIs
- Normalizing heterogeneous data formats into a unified schema
- Handling missing data, outliers, and sensor calibration issues in time-series
- Designing data retention and downsampling policies

### ML & Signal Detection
- Statistical anomaly detection: Z-score, IQR, rolling baselines
- Seasonal decomposition of time-series data
- DBSCAN clustering for spatial-temporal pattern detection
- How to serve ML results through an event-driven architecture

---

## Development Phases

### Phase 1 — Research & Architecture Design (1–2 weeks)
Do not write code. Explore every data source manually. Pull sample responses. Understand the shape of each dataset. Model your unified `ObservationEvent` schema on paper. Design the Kafka topic structure. Decide which anomaly detection problems to solve first. Write an Architecture Decision Record (ADR) document. This phase is what separates engineers who understand systems from those who just implement features.

Specific research tasks:
- Register at AQICN and pull live Almaty air quality readings
- Pull 30 days of USGS earthquake data for Central Asia
- Explore NASA FIRMS API for Kazakhstan fire hotspots
- Request access to Copernicus Sentinel-2 imagery API
- Explore data.egov.kz API and catalogue available environmental datasets
- Document what Kazhydromet publishes and what can be ingested

### Phase 2 — Ingestion Core (2–3 weeks)
Stand up Kafka, PostgreSQL + TimescaleDB + PostGIS, and Redis with Docker Compose. Build ingestion adapters for two sources: AQICN (air quality) and USGS (seismic). Get raw data flowing into Kafka and into the database. No processing, no anomaly detection. Just clean, reliable, observable data flow.

### Phase 3 — Processing & Storage (2–3 weeks)
Build the processing consumer. Implement hypertables and PostGIS geometry columns. Build the normalization and enrichment logic. Configure your first continuous aggregates for air quality hourly means. Test geospatial queries. Add the NASA FIRMS fire ingestion adapter.

### Phase 4 — API Layer (2 weeks)
Build the REST API. Implement Redis caching. Add WebSocket support. Add the Kazhydromet adapter (the scraping challenge). Write OpenAPI documentation.

### Phase 5 — Anomaly Detection (2–3 weeks)
Build the Python sidecar. Implement air quality spike detection first — it's the most straightforward and immediately testable. Add seismic cluster detection. Wire results back through Kafka into the Alert Engine.

### Phase 6 — Frontend (2–3 weeks)
Build the React dashboard. Mapbox Kazakhstan map with real observation data. Regional detail panel with charts. WebSocket alert feed. Make it something you would screenshot.

### Phase 7 — Hardening & Portfolio Presentation (1–2 weeks)
Add Micrometer metrics and a Grafana dashboard showing ingestion rate, processing lag, API latency, and alert volume. Write a thorough README with architecture diagrams. Write one blog post — in Kazakh, Russian, or English — explaining a specific engineering decision. Record a 3-minute demo video. This is what turns a finished project into a career asset.

**Total estimated timeline: 3–4 months of serious part-time work.**

---

## Why This Works as a Portfolio Piece

A hiring manager reviewing your repository will see:

- A system solving a **real, documented problem** in a specific country — not a generic exercise
- Multiple non-trivial integrations, each genuinely earning its place
- **Advanced PostgreSQL** — TimescaleDB and PostGIS are rare skills at the mid-level
- A proper **event-driven architecture** that maps directly to fintech, IoT, logistics, and climate tech
- **Geospatial engineering** — a marketable specialization that most Java developers lack entirely
- **Polyglot architecture** — Java for orchestration and APIs, Python for data science
- Observability, documentation, and production-readiness signals most portfolio projects skip
- A genuine story: *"I built this because Kazakhstan had the data but no platform to unify it"*

That last point matters more than any technology. Every senior engineer who reviews your work will ask why you built it. "Because my country has serious environmental problems and no developer infrastructure around the data" is a better answer than anything else you could say.

---

## Potential Real-World Impact

If Zher works well, it is not merely a portfolio piece:

- Environmental researchers at Kazakhstani universities currently lack a unified API over domestic environmental data. Zher could be that API.
- Journalists covering air quality, water issues, or seismic risk have no programmatic access to correlated historical data. Zher could enable that reporting.
- NGOs working on the Aral Sea crisis, Almaty air pollution, or steppe fire response could use alert feeds from Zher to improve their work.
- The platform could be proposed as an open-source contribution to data.egov.kz or offered to Kazhydromet as a reference implementation for their own developer portal.

You are not building this instead of something useful. You might be building something actually useful.

---

*Project name: Zher (Жер)*
*Primary language: Java 21 (Spring Boot 3)*
*Architecture: Event-driven microservices*
*Domain: Environmental & geophysical intelligence, Kazakhstan*
*Data sources: Kazhydromet, AQICN, USGS, NASA FIRMS, Copernicus, data.egov.kz*
