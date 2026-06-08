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

echo "All topics created. Current topics:"
docker exec $KAFKA_CONTAINER kafka-topics --bootstrap-server localhost:9092 --list
