package kz.zher.ingestion.kafka;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Component;

/**
 * Producer for raw air quality events.
 * Publishes raw air quality data to Kafka topic: raw.air_quality
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class AirQualityProducer {

    private final KafkaTemplate<String, String> kafkaTemplate;

    private static final String TOPIC = "raw.air_quality";

    /**
     * Publish raw air quality data to Kafka.
     *
     * @param city The city where the measurement was taken
     * @param data The raw JSON response from AQICN API
     */
    public void publishRawAirQuality(String city, String data) {
        try {
            kafkaTemplate.send(TOPIC, city, data);
            log.info("Published air quality data to Kafka topic '{}' for city: {}", TOPIC, city);
        } catch (Exception e) {
            log.error("Failed to publish air quality data to Kafka for city: {}", city, e);
        }
    }
}

