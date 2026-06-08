# Zher Platform — Setup Guide

**Document type:** Operational Guide  
**Status:** v1.0  
**Purpose:** Complete step-by-step from empty machine to running local development environment

---

## Prerequisites

Before starting, verify these are installed on your MacBook M4:

```bash
java -version          # must be 21
mvn -version           # must be 3.9+
docker --version       # must be 24+
docker compose version # must be 2.x (plugin syntax, not docker-compose)
node --version         # must be 20+
python3 --version      # must be 3.11+
git --version
```

Install anything missing via Homebrew:
```bash
brew install openjdk@21 maven node python@3.11
brew install --cask docker
```

Set Java 21 as default if you have multiple versions:
```bash
export JAVA_HOME=$(/usr/libexec/java_home -v 21)
echo 'export JAVA_HOME=$(/usr/libexec/java_home -v 21)' >> ~/.zshrc
```

---

## Step 1 — Create the GitHub Repository

1. Go to github.com → New repository
2. Name: `zher`
3. Description: `Environmental intelligence platform for Kazakhstan — unified pipeline for air quality, seismic, climate and fire data`
4. Visibility: **Public**
5. Initialize with: README, `.gitignore` → Java template, License → MIT
6. Click **Create repository**

Clone it:
```bash
git clone https://github.com/YOUR_USERNAME/zher.git
cd zher
```

---

## Step 2 — Create the Repository Skeleton

Run these commands from the root of your cloned repo:

```bash
# Create all service directories
mkdir -p zher-common/src/main/java/kz/zher/common/{domain,dto,event,util}
mkdir -p zher-common/src/test/java/kz/zher/common

mkdir -p zher-ingestion/src/main/java/kz/zher/ingestion/{adapter,config,kafka,scheduler}
mkdir -p zher-ingestion/src/main/resources
mkdir -p zher-ingestion/src/test/java/kz/zher/ingestion

mkdir -p zher-processing/src/main/java/kz/zher/processing/{consumer,normalizer,enricher,repository,config}
mkdir -p zher-processing/src/main/resources/db/migration
mkdir -p zher-processing/src/test/java/kz/zher/processing

mkdir -p zher-query/src/main/java/kz/zher/query/{controller,service,repository,cache,config}
mkdir -p zher-query/src/main/resources
mkdir -p zher-query/src/test/java/kz/zher/query

mkdir -p zher-alert/src/main/java/kz/zher/alert/{consumer,evaluator,repository,publisher,config}
mkdir -p zher-alert/src/main/resources/db/migration
mkdir -p zher-alert/src/test/java/kz/zher/alert

mkdir -p zher-notifier/src/main/java/kz/zher/notifier/{subscriber,websocket,config}
mkdir -p zher-notifier/src/main/resources
mkdir -p zher-notifier/src/test/java/kz/zher/notifier

mkdir -p zher-gateway/src/main/java/kz/zher/gateway/config
mkdir -p zher-gateway/src/main/resources

mkdir -p zher-anomaly/{models,tests}
mkdir -p zher-frontend/src

mkdir -p docker/grafana/dashboards
mkdir -p docker/grafana/provisioning/{dashboards,datasources}
mkdir -p docs/adr
mkdir -p docs/diagrams
mkdir -p scripts
```

---

## Step 3 — Create the Root Parent POM

Create `pom.xml` in the repo root with the content from `04-maven-structure.md` (Section 2).

Then create `pom.xml` files for each module. The minimum viable `pom.xml` for `zher-common`:

```bash
cat > zher-common/pom.xml << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0
         https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <parent>
        <groupId>kz.zher</groupId>
        <artifactId>zher-parent</artifactId>
        <version>0.1.0-SNAPSHOT</version>
    </parent>

    <artifactId>zher-common</artifactId>
    <name>Zher Common</name>
    <packaging>jar</packaging>

    <dependencies>
        <dependency>
            <groupId>com.fasterxml.jackson.core</groupId>
            <artifactId>jackson-databind</artifactId>
        </dependency>
        <dependency>
            <groupId>jakarta.validation</groupId>
            <artifactId>jakarta.validation-api</artifactId>
        </dependency>
    </dependencies>
</project>
EOF
```

For each Spring Boot service (`zher-ingestion`, `zher-processing`, `zher-query`, `zher-alert`, `zher-notifier`), use the service POM template from `04-maven-structure.md` (Section 4), adjusting the `artifactId`, name, and dependencies per service.

For `zher-gateway`, add `spring-cloud-starter-gateway` instead of `spring-boot-starter-web`.

Verify the multi-module build compiles:
```bash
mvn clean compile -DskipTests
```

All modules should compile with `BUILD SUCCESS`. Fix any dependency issues before proceeding.

---

## Step 4 — Generate Spring Boot Application Classes

For each Spring Boot service, create the main application class. Example for `zher-ingestion`:

```bash
cat > zher-ingestion/src/main/java/kz/zher/ingestion/IngestionApplication.java << 'EOF'
package kz.zher.ingestion;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
public class IngestionApplication {
    public static void main(String[] args) {
        SpringApplication.run(IngestionApplication.class, args);
    }
}
EOF
```

Repeat for each service with the appropriate package and class name:
- `zher-processing` → `ProcessingApplication.java` (no `@EnableScheduling`)
- `zher-query` → `QueryApplication.java`
- `zher-alert` → `AlertApplication.java`
- `zher-notifier` → `NotifierApplication.java`
- `zher-gateway` → `GatewayApplication.java`

---

## Step 5 — Create application.yml Files

Create `src/main/resources/application.yml` for each service. Minimum for `zher-ingestion`:

```yaml
spring:
  application:
    name: zher-ingestion

  kafka:
    bootstrap-servers: ${KAFKA_BOOTSTRAP_SERVERS:localhost:9092}
    producer:
      key-serializer: org.apache.kafka.common.serialization.StringSerializer
      value-serializer: org.springframework.kafka.support.serializer.JsonSerializer
      acks: all
      retries: 3
      properties:
        enable.idempotence: true
        max.in.flight.requests.per.connection: 1

  data:
    redis:
      host: ${REDIS_HOST:localhost}
      port: ${REDIS_PORT:6379}

server:
  port: 8081

management:
  endpoints:
    web:
      exposure:
        include: health,metrics,prometheus
  metrics:
    export:
      prometheus:
        enabled: true

logging:
  level:
    kz.zher: DEBUG
    org.springframework.kafka: INFO
```

Adjust `server.port` per service (see port assignments in `04-maven-structure.md`).

---

## Step 6 — Create the .env Files

Create `.env.example` in the repo root (committed to Git — documents all required variables):

```bash
cat > .env.example << 'EOF'
# Database
DB_HOST=localhost
DB_PORT=5432
DB_NAME=zher
DB_USER=zher
DB_PASS=changeme

# Kafka
KAFKA_BOOTSTRAP_SERVERS=localhost:9092

# Redis
REDIS_HOST=localhost
REDIS_PORT=6379

# API Keys — register at the listed URLs
AQICN_API_TOKEN=                    # https://aqicn.org/data-platform/token/
NASA_API_KEY=                        # https://api.nasa.gov
COPERNICUS_CLIENT_ID=                # https://dataspace.copernicus.eu
COPERNICUS_CLIENT_SECRET=
MAPBOX_TOKEN=                        # https://mapbox.com

# JWT (generate a secure random string for local dev)
JWT_SECRET=changeme-use-a-long-random-string-in-production
EOF
```

Copy it and fill in real values:
```bash
cp .env.example .env
# edit .env with your actual API keys — this file is gitignored
```

Add `.env` to `.gitignore` (should already be there from the Java template, but verify):
```bash
echo ".env" >> .gitignore
```

---

## Step 7 — Create the Docker Compose Stack

Create `docker/docker-compose.yml`:

```yaml
version: '3.8'

services:

  postgres:
    image: timescale/timescaledb-ha:pg16-latest
    container_name: zher-postgres
    environment:
      POSTGRES_DB: zher
      POSTGRES_USER: zher
      POSTGRES_PASSWORD: ${DB_PASS:-zher}
    ports:
      - "5432:5432"
    volumes:
      - pgdata:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U zher"]
      interval: 10s
      timeout: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    container_name: zher-redis
    ports:
      - "6379:6379"
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 3s
      retries: 5

  zookeeper:
    image: confluentinc/cp-zookeeper:7.6.0
    container_name: zher-zookeeper
    environment:
      ZOOKEEPER_CLIENT_PORT: 2181
      ZOOKEEPER_TICK_TIME: 2000

  kafka:
    image: confluentinc/cp-kafka:7.6.0
    container_name: zher-kafka
    depends_on:
      - zookeeper
    ports:
      - "9092:9092"
    environment:
      KAFKA_BROKER_ID: 1
      KAFKA_ZOOKEEPER_CONNECT: zookeeper:2181
      KAFKA_ADVERTISED_LISTENERS: PLAINTEXT://localhost:9092,PLAINTEXT_INTERNAL://kafka:29092
      KAFKA_LISTENER_SECURITY_PROTOCOL_MAP: PLAINTEXT:PLAINTEXT,PLAINTEXT_INTERNAL:PLAINTEXT
      KAFKA_INTER_BROKER_LISTENER_NAME: PLAINTEXT_INTERNAL
      KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR: 1
      KAFKA_AUTO_CREATE_TOPICS_ENABLE: 'false'
    healthcheck:
      test: ["CMD", "kafka-broker-api-versions", "--bootstrap-server", "localhost:9092"]
      interval: 15s
      timeout: 10s
      retries: 10

  kafka-ui:
    image: provectuslabs/kafka-ui:latest
    container_name: zher-kafka-ui
    ports:
      - "8090:8080"
    environment:
      KAFKA_CLUSTERS_0_NAME: zher-local
      KAFKA_CLUSTERS_0_BOOTSTRAPSERVERS: kafka:29092
    depends_on:
      - kafka

  prometheus:
    image: prom/prometheus:latest
    container_name: zher-prometheus
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus.yml:/etc/prometheus/prometheus.yml

  grafana:
    image: grafana/grafana:latest
    container_name: zher-grafana
    ports:
      - "3001:3000"
    volumes:
      - grafana-data:/var/lib/grafana
      - ./grafana/provisioning:/etc/grafana/provisioning
      - ./grafana/dashboards:/var/lib/grafana/dashboards
    environment:
      GF_SECURITY_ADMIN_PASSWORD: admin

volumes:
  pgdata:
  grafana-data:
```

Create `docker/prometheus.yml`:

```yaml
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'zher-ingestion'
    static_configs:
      - targets: ['host.docker.internal:8081']
    metrics_path: /actuator/prometheus

  - job_name: 'zher-processing'
    static_configs:
      - targets: ['host.docker.internal:8082']
    metrics_path: /actuator/prometheus

  - job_name: 'zher-query'
    static_configs:
      - targets: ['host.docker.internal:8083']
    metrics_path: /actuator/prometheus

  - job_name: 'zher-alert'
    static_configs:
      - targets: ['host.docker.internal:8084']
    metrics_path: /actuator/prometheus

  - job_name: 'zher-gateway'
    static_configs:
      - targets: ['host.docker.internal:8080']
    metrics_path: /actuator/prometheus
```

---

## Step 8 — Create Kafka Topics Script

```bash
cat > scripts/create-topics.sh << 'EOF'
#!/bin/bash
KAFKA_CONTAINER="zher-kafka"

create_topic() {
    docker exec $KAFKA_CONTAINER \
        kafka-topics --create \
        --bootstrap-server localhost:9092 \
        --topic "$1" \
        --partitions "$2" \
        --replication-factor 1 \
        --if-not-exists
    echo "Topic created: $1"
}

echo "Creating Zher Kafka topics..."

create_topic "raw.air_quality"    3
create_topic "raw.seismic"        3
create_topic "raw.weather"        3
create_topic "raw.fires"          3
create_topic "raw.satellite"      3
create_topic "raw.egov"           3
create_topic "processed.observations" 6
create_topic "signals.anomaly"    3
create_topic "dlq.ingestion"      1
create_topic "dlq.processing"     1

echo "All topics created."
kafka-topics --bootstrap-server localhost:9092 --list
EOF

chmod +x scripts/create-topics.sh
```

---

## Step 9 — Start the Infrastructure

```bash
cd docker
docker compose up -d
```

Wait ~30 seconds for Kafka to fully initialize, then verify:

```bash
# All containers running?
docker compose ps

# Postgres accepting connections?
docker exec zher-postgres pg_isready -U zher

# Redis responding?
docker exec zher-redis redis-cli ping    # should return PONG

# Kafka broker up?
docker exec zher-kafka kafka-broker-api-versions --bootstrap-server localhost:9092
```

Then create Kafka topics:
```bash
cd ..
bash scripts/create-topics.sh
```

Verify topics exist at http://localhost:8090 (Kafka UI).

---

## Step 10 — Verify Flyway & Database

Run `zher-processing` once with the Flyway migrations to initialize the schema:

```bash
cd zher-processing
mvn spring-boot:run -Dspring-boot.run.profiles=local
```

It will run Flyway migrations on startup. Verify:
```bash
docker exec -it zher-postgres psql -U zher -d zher -c "\dt"
```

You should see the tables from your migrations. Verify TimescaleDB and PostGIS:
```bash
docker exec -it zher-postgres psql -U zher -d zher \
  -c "SELECT extname, extversion FROM pg_extension WHERE extname IN ('timescaledb','postgis');"
```

Both extensions should appear.

---

## Step 11 — Open in IntelliJ

1. Open IntelliJ → **Open** → select the root `zher/` directory
2. IntelliJ will detect the root `pom.xml` and import all modules automatically
3. When prompted, select **Trust Project**
4. Wait for Maven indexing to complete (~2 min)
5. Go to **File → Project Structure → Project** and verify SDK is set to Java 21
6. In the Maven panel (right sidebar), verify all 7 modules appear

Run configuration per service: **Run → Edit Configurations → + → Spring Boot**. Set the main class and module for each service.

---

## Step 12 — First Smoke Test

Write the absolute minimum first code — a scheduled job in `zher-ingestion` that calls the AQICN API and logs the response. Goal: prove the full path from scheduler → HTTP call → Kafka publish → console works.

This is the single deliverable of Phase 2, Week 1. Everything else builds on top of it.

---

## Daily Development Workflow

```bash
# Start infrastructure (if not running)
cd docker && docker compose up -d && cd ..

# Run a specific service
cd zher-ingestion && mvn spring-boot:run

# Build all modules (skip tests for speed)
mvn clean package -DskipTests

# Run tests for one module
cd zher-processing && mvn test

# Check Kafka messages live
# → open http://localhost:8090 (Kafka UI)

# Check service health
curl http://localhost:8081/actuator/health

# Tail logs for a running service
# (configure in IntelliJ run configuration or use console output)
```

---

## Environment Summary

| URL | What |
|---|---|
| http://localhost:8080 | API Gateway (main entry point) |
| http://localhost:8090 | Kafka UI — inspect topics and messages |
| http://localhost:9090 | Prometheus — raw metrics |
| http://localhost:3001 | Grafana — dashboards (admin/admin) |
| localhost:5432 | PostgreSQL (user: zher, db: zher) |
| localhost:6379 | Redis |
| localhost:9092 | Kafka broker |
