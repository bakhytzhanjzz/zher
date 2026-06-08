# Zher Platform — Kafka Topic Design & Event Schemas

**Document type:** Technical Reference  
**Status:** Baseline — v1.0  
**Scope:** All Kafka topics, message schemas, consumer groups, retention policies

---

## 1. Topic Naming Convention

```
{stage}.{domain}[.{qualifier}]
```

- **stage:** `raw` | `processed` | `signals` | `dlq`
- **domain:** `air_quality` | `seismic` | `weather` | `fires` | `satellite` | `egov`
- **qualifier:** optional sub-classification

Examples: `raw.air_quality`, `processed.observations`, `signals.anomaly`, `dlq.ingestion`

---

## 2. Topic Inventory

| Topic | Producer | Consumers | Partitions | Retention |
|---|---|---|---|---|
| `raw.air_quality` | zher-ingestion | zher-processing | 3 | 7 days |
| `raw.seismic` | zher-ingestion | zher-processing | 3 | 7 days |
| `raw.weather` | zher-ingestion | zher-processing | 3 | 7 days |
| `raw.fires` | zher-ingestion | zher-processing | 3 | 7 days |
| `raw.satellite` | zher-ingestion | zher-processing | 3 | 7 days |
| `raw.egov` | zher-ingestion | zher-processing | 3 | 7 days |
| `processed.observations` | zher-processing | zher-anomaly, zher-query (optional consumer) | 6 | 30 days |
| `signals.anomaly` | zher-anomaly | zher-alert | 3 | 14 days |
| `dlq.ingestion` | zher-ingestion (on failure) | manual / monitoring | 1 | 30 days |
| `dlq.processing` | zher-processing (on failure) | manual / monitoring | 1 | 30 days |

---

## 3. Consumer Groups

| Consumer Group ID | Service | Topics consumed |
|---|---|---|
| `zher-processing-group` | zher-processing | all `raw.*` topics |
| `zher-anomaly-group` | zher-anomaly | `processed.observations` |
| `zher-alert-group` | zher-alert | `signals.anomaly` |

Each consumer group maintains independent offsets. Adding a new consumer (e.g. a future ML training pipeline) means creating a new consumer group — existing groups are unaffected.

---

## 4. Message Schemas

All messages are JSON-serialized. Avro or Protobuf is future scope once schemas stabilize.

### 4.1 Raw Event Envelope

All messages on `raw.*` topics use this wrapper:

```json
{
  "eventId": "uuid-v4",
  "source": "AQICN | USGS | KAZHYDROMET | FIRMS | COPERNICUS | EGOV",
  "sourceType": "AIR_QUALITY | SEISMIC | WEATHER | FIRE | SATELLITE | ADMINISTRATIVE",
  "ingestedAt": "2025-06-01T14:23:00Z",
  "schemaVersion": "1.0",
  "payload": { ... }
}
```

The `payload` field contains the raw API response as-is. `zher-processing` is the only service that interprets the payload's internal structure.

---

### 4.2 ObservationEvent (processed.observations)

This is the normalized, unified schema. Every processed event — regardless of source — becomes an `ObservationEvent`.

```json
{
  "observationId": "uuid-v4",
  "sourceEventId": "uuid-v4",
  "observationType": "AIR_QUALITY | SEISMIC | WEATHER | FIRE | SATELLITE",
  "dataSource": "AQICN | USGS | KAZHYDROMET | FIRMS | COPERNICUS | EGOV",
  "observedAt": "2025-06-01T14:00:00Z",
  "processedAt": "2025-06-01T14:23:05Z",

  "location": {
    "latitude": 43.2567,
    "longitude": 76.9286,
    "cityName": "Almaty",
    "regionCode": "ALM",
    "regionName": "Almaty Oblast",
    "districtName": "Medeu District"
  },

  "measurements": {
    "pm25": 45.2,
    "pm10": 78.1,
    "aqi": 121,
    "aqiCategory": "UNHEALTHY_FOR_SENSITIVE",
    "magnitude": null,
    "depth": null,
    "temperature": null,
    "windSpeed": null,
    "windDirection": null
  },

  "severity": "LOW | MODERATE | HIGH | CRITICAL",
  "qualityFlag": "GOOD | SUSPECT | BAD",
  "rawEventId": "uuid-v4",

  "metadata": {
    "stationId": "A74197",
    "stationName": "Almaty Pushkin St.",
    "instrumentType": "GAIA_SENSOR"
  }
}
```

Null fields are always present in the schema (explicit nulls, not omitted). This makes deserialization predictable for all consumers.

---

### 4.3 AnomalySignal (signals.anomaly)

```json
{
  "signalId": "uuid-v4",
  "detectedAt": "2025-06-01T14:25:00Z",
  "anomalyType": "AIR_QUALITY_SPIKE | SEISMIC_CLUSTER | FIRE_EXPANSION | DUST_STORM_RISK",
  "severity": "WARNING | HIGH | CRITICAL",

  "affectedRegion": {
    "regionCode": "ALM",
    "regionName": "Almaty Oblast",
    "boundingBox": {
      "minLat": 43.0, "maxLat": 43.5,
      "minLon": 76.5, "maxLon": 77.5
    }
  },

  "triggeringObservations": ["uuid-v4", "uuid-v4"],

  "detectionModel": "Z_SCORE_ROLLING | DBSCAN_CLUSTER | EXPANSION_RATE | WIND_VECTOR",
  "modelVersion": "1.0.0",
  "confidenceScore": 0.87,

  "context": {
    "baselineValue": 42.1,
    "observedValue": 145.8,
    "deviationFactor": 3.47,
    "windowPeriodHours": 168
  },

  "description": "PM2.5 at Almaty Pushkin St. is 3.47σ above 7-day hourly baseline. Observed: 145.8 μg/m³, baseline: 42.1 μg/m³."
}
```

---

## 5. Kafka Configuration (application.yml excerpt)

```yaml
spring:
  kafka:
    bootstrap-servers: ${KAFKA_BOOTSTRAP_SERVERS:localhost:9092}
    producer:
      key-serializer: org.apache.kafka.common.serialization.StringSerializer
      value-serializer: org.springframework.kafka.support.serializer.JsonSerializer
      acks: all                          # wait for all replicas
      retries: 3
      properties:
        enable.idempotence: true         # exactly-once producer semantics
        max.in.flight.requests.per.connection: 1
    consumer:
      key-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      value-deserializer: org.springframework.kafka.support.serializer.JsonDeserializer
      auto-offset-reset: earliest
      enable-auto-commit: false          # manual offset commits only
      properties:
        isolation.level: read_committed
```

**Why `enable-auto-commit: false`:** Offsets are committed only after successful processing and database write. If `zher-processing` crashes mid-batch, messages are reprocessed on restart — no data loss.

**Why `acks: all`:** Every message is confirmed by all in-sync replicas before the producer considers it sent. In a single-broker local setup this makes no difference; in production it prevents message loss on broker failure.

---

## 6. Dead Letter Queue Strategy

When a message fails processing after 3 retries:

1. The original message is published to the appropriate DLQ topic (`dlq.ingestion` or `dlq.processing`)
2. The DLQ message includes the original payload plus error metadata:

```json
{
  "originalTopic": "raw.air_quality",
  "originalOffset": 1042,
  "originalPartition": 2,
  "failedAt": "2025-06-01T14:23:45Z",
  "errorType": "JsonParseException",
  "errorMessage": "Unexpected token at position 145",
  "retryCount": 3,
  "originalPayload": { ... }
}
```

3. A Micrometer counter `zher.dlq.messages` is incremented — visible on Grafana dashboard
4. DLQ messages are reviewed manually and either replayed or discarded

DLQs are not consumed automatically. They exist for debugging and operational visibility.
