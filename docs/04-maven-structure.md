# Zher Platform — Maven Multi-Module Structure

**Document type:** Technical Reference  
**Status:** Baseline — v1.0  
**Scope:** Repository layout, Maven module hierarchy, shared dependencies, naming conventions

---

## 1. Repository Layout

```
zher/
│
├── pom.xml                          ← root parent POM (no code)
│
├── zher-common/                     ← shared library (no Spring Boot)
│   ├── pom.xml
│   └── src/main/java/kz/zher/common/
│       ├── domain/                  ← ObservationEvent, AnomalySignal, etc.
│       ├── dto/                     ← API request/response DTOs
│       └── util/                    ← shared utilities
│
├── zher-ingestion/                  ← Spring Boot service
│   ├── pom.xml
│   └── src/
│       ├── main/java/kz/zher/ingestion/
│       │   ├── IngestionApplication.java
│       │   ├── adapter/             ← one class per data source
│       │   ├── config/
│       │   └── kafka/
│       └── main/resources/
│           └── application.yml
│
├── zher-processing/                 ← Spring Boot service
│   ├── pom.xml
│   └── src/
│       ├── main/java/kz/zher/processing/
│       │   ├── ProcessingApplication.java
│       │   ├── consumer/
│       │   ├── normalizer/
│       │   ├── enricher/
│       │   └── repository/
│       └── main/resources/
│           ├── application.yml
│           └── db/migration/        ← Flyway SQL files
│
├── zher-query/                      ← Spring Boot service
│   ├── pom.xml
│   └── src/main/java/kz/zher/query/
│       ├── QueryApplication.java
│       ├── controller/
│       ├── service/
│       ├── repository/
│       └── cache/
│
├── zher-anomaly/                    ← Python FastAPI service (not Maven)
│   ├── main.py
│   ├── requirements.txt
│   ├── models/
│   └── Dockerfile
│
├── zher-alert/                      ← Spring Boot service
│   ├── pom.xml
│   └── src/main/java/kz/zher/alert/
│       ├── AlertApplication.java
│       ├── consumer/
│       ├── evaluator/
│       ├── repository/
│       └── publisher/
│
├── zher-notifier/                   ← Spring Boot service
│   ├── pom.xml
│   └── src/main/java/kz/zher/notifier/
│       ├── NotifierApplication.java
│       ├── subscriber/
│       └── websocket/
│
├── zher-gateway/                    ← Spring Cloud Gateway
│   ├── pom.xml
│   └── src/main/java/kz/zher/gateway/
│       ├── GatewayApplication.java
│       └── config/
│
├── zher-frontend/                   ← React app (not Maven)
│   ├── package.json
│   ├── src/
│   └── Dockerfile
│
├── docker/
│   ├── docker-compose.yml           ← full local stack
│   ├── docker-compose.infra.yml     ← infra only (Kafka, PG, Redis)
│   └── grafana/
│       └── dashboards/
│
├── docs/
│   ├── adr/
│   │   ├── ADR-001-architecture-overview.md
│   │   ├── ADR-002-kafka-topic-design.md
│   │   └── ADR-003-database-design.md
│   └── diagrams/
│
├── scripts/
│   ├── seed-regions.sh              ← loads KZ boundary GeoJSON into PostGIS
│   └── create-topics.sh             ← creates Kafka topics
│
├── .env.example                     ← all required env vars documented
├── .gitignore
├── README.md
└── ARCHITECTURE.md                  ← links to all docs/adr/ files
```

---

## 2. Root Parent POM

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0
         https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>kz.zher</groupId>
    <artifactId>zher-parent</artifactId>
    <version>0.1.0-SNAPSHOT</version>
    <packaging>pom</packaging>
    <name>Zher Platform — Parent</name>

    <modules>
        <module>zher-common</module>
        <module>zher-ingestion</module>
        <module>zher-processing</module>
        <module>zher-query</module>
        <module>zher-alert</module>
        <module>zher-notifier</module>
        <module>zher-gateway</module>
    </modules>

    <parent>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>3.3.5</version>
        <relativePath/>
    </parent>

    <properties>
        <java.version>21</java.version>
        <maven.compiler.source>21</maven.compiler.source>
        <maven.compiler.target>21</maven.compiler.target>
        <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>

        <!-- Dependency versions — defined once here, referenced everywhere -->
        <spring-cloud.version>2023.0.3</spring-cloud.version>
        <lombok.version>1.18.34</lombok.version>
        <mapstruct.version>1.5.5.Final</mapstruct.version>
        <testcontainers.version>1.19.8</testcontainers.version>
        <postgis-jdbc.version>2021.1.0</postgis-jdbc.version>
    </properties>

    <dependencyManagement>
        <dependencies>
            <!-- Spring Cloud BOM -->
            <dependency>
                <groupId>org.springframework.cloud</groupId>
                <artifactId>spring-cloud-dependencies</artifactId>
                <version>${spring-cloud.version}</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>

            <!-- Internal modules -->
            <dependency>
                <groupId>kz.zher</groupId>
                <artifactId>zher-common</artifactId>
                <version>${project.version}</version>
            </dependency>

            <!-- Lombok -->
            <dependency>
                <groupId>org.projectlombok</groupId>
                <artifactId>lombok</artifactId>
                <version>${lombok.version}</version>
                <scope>provided</scope>
            </dependency>

            <!-- MapStruct -->
            <dependency>
                <groupId>org.mapstruct</groupId>
                <artifactId>mapstruct</artifactId>
                <version>${mapstruct.version}</version>
            </dependency>

            <!-- Testcontainers BOM -->
            <dependency>
                <groupId>org.testcontainers</groupId>
                <artifactId>testcontainers-bom</artifactId>
                <version>${testcontainers.version}</version>
                <type>pom</type>
                <scope>import</scope>
            </dependency>

            <!-- PostGIS JDBC -->
            <dependency>
                <groupId>net.postgis</groupId>
                <artifactId>postgis-jdbc</artifactId>
                <version>${postgis-jdbc.version}</version>
            </dependency>
        </dependencies>
    </dependencyManagement>

    <!-- Dependencies inherited by ALL modules -->
    <dependencies>
        <dependency>
            <groupId>org.projectlombok</groupId>
            <artifactId>lombok</artifactId>
            <scope>provided</scope>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-test</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>

    <build>
        <pluginManagement>
            <plugins>
                <plugin>
                    <groupId>org.springframework.boot</groupId>
                    <artifactId>spring-boot-maven-plugin</artifactId>
                    <configuration>
                        <excludes>
                            <exclude>
                                <groupId>org.projectlombok</groupId>
                                <artifactId>lombok</artifactId>
                            </exclude>
                        </excludes>
                    </configuration>
                </plugin>
                <plugin>
                    <groupId>org.apache.maven.plugins</groupId>
                    <artifactId>maven-compiler-plugin</artifactId>
                    <configuration>
                        <annotationProcessorPaths>
                            <path>
                                <groupId>org.projectlombok</groupId>
                                <artifactId>lombok</artifactId>
                            </path>
                            <path>
                                <groupId>org.mapstruct</groupId>
                                <artifactId>mapstruct-processor</artifactId>
                                <version>${mapstruct.version}</version>
                            </path>
                        </annotationProcessorPaths>
                    </configuration>
                </plugin>
            </plugins>
        </pluginManagement>
    </build>
</project>
```

---

## 3. zher-common POM

```xml
<project ...>
    <parent>
        <groupId>kz.zher</groupId>
        <artifactId>zher-parent</artifactId>
        <version>0.1.0-SNAPSHOT</version>
    </parent>

    <artifactId>zher-common</artifactId>
    <name>Zher Common</name>
    <packaging>jar</packaging>

    <!-- No Spring Boot parent — this is a plain library -->
    <!-- No spring-boot-maven-plugin — no executable jar needed -->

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
```

---

## 4. Service POM Template (e.g. zher-ingestion)

```xml
<project ...>
    <parent>
        <groupId>kz.zher</groupId>
        <artifactId>zher-parent</artifactId>
        <version>0.1.0-SNAPSHOT</version>
    </parent>

    <artifactId>zher-ingestion</artifactId>
    <name>Zher Ingestion Service</name>

    <dependencies>
        <!-- Internal -->
        <dependency>
            <groupId>kz.zher</groupId>
            <artifactId>zher-common</artifactId>
        </dependency>

        <!-- Spring Boot -->
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-web</artifactId>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-actuator</artifactId>
        </dependency>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-data-redis</artifactId>
        </dependency>

        <!-- Kafka -->
        <dependency>
            <groupId>org.springframework.kafka</groupId>
            <artifactId>spring-kafka</artifactId>
        </dependency>

        <!-- Observability -->
        <dependency>
            <groupId>io.micrometer</groupId>
            <artifactId>micrometer-registry-prometheus</artifactId>
        </dependency>

        <!-- Test -->
        <dependency>
            <groupId>org.testcontainers</groupId>
            <artifactId>kafka</artifactId>
            <scope>test</scope>
        </dependency>
    </dependencies>

    <build>
        <plugins>
            <plugin>
                <groupId>org.springframework.boot</groupId>
                <artifactId>spring-boot-maven-plugin</artifactId>
            </plugin>
        </plugins>
    </build>
</project>
```

---

## 5. Package Naming Convention

```
kz.zher.{service}.{layer}

kz.zher.ingestion.adapter        ← external API adapters
kz.zher.ingestion.config         ← Spring configuration classes
kz.zher.ingestion.kafka          ← Kafka producer setup
kz.zher.ingestion.scheduler      ← @Scheduled job wrappers

kz.zher.processing.consumer      ← Kafka @KafkaListener classes
kz.zher.processing.normalizer    ← source-specific normalization
kz.zher.processing.enricher      ← PostGIS lookups, AQI calculation
kz.zher.processing.repository    ← Spring Data JPA repositories

kz.zher.query.controller         ← REST controllers
kz.zher.query.service            ← business logic
kz.zher.query.repository         ← read-side queries
kz.zher.query.cache              ← Redis cache management

kz.zher.common.domain            ← core domain objects (no Spring)
kz.zher.common.dto               ← API DTOs
kz.zher.common.event             ← Kafka event POJOs
kz.zher.common.util              ← shared utilities
```

---

## 6. Port Assignments

| Service | Port | Notes |
|---|---|---|
| zher-gateway | 8080 | Only service exposed externally |
| zher-ingestion | 8081 | Internal only; actuator on 8081/actuator |
| zher-processing | 8082 | Internal only |
| zher-query | 8083 | Internal only; called by gateway |
| zher-alert | 8084 | Internal only; called by gateway |
| zher-notifier | 8085 | Internal only; WebSocket via gateway |
| PostgreSQL | 5432 | |
| Redis | 6379 | |
| Kafka | 9092 | |
| Kafka UI | 8090 | Dev tooling only |
| Prometheus | 9090 | |
| Grafana | 3001 | |
| zher-frontend | 3000 | Dev server |
| zher-anomaly (Python) | 8086 | Internal only |
