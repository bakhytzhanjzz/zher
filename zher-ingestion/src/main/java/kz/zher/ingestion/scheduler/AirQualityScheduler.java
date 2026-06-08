package kz.zher.ingestion.scheduler;

import kz.zher.ingestion.adapter.AqicnAdapter;
import kz.zher.ingestion.kafka.AirQualityProducer;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

/**
 * Scheduled task for ingesting air quality data from AQICN API.
 * This is the smoke test for the ingestion pipeline.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class AirQualityScheduler {

    private final AqicnAdapter aqicnAdapter;
    private final AirQualityProducer airQualityProducer;

    /**
     * Fetch air quality data for Kazakhstan cities every 5 minutes.
     * This is the smoke test: fetch from AQICN API and publish to Kafka.
     */
    @Scheduled(fixedDelay = 300000) // 5 minutes
    public void fetchAirQualityData() {
        log.info("Starting air quality ingestion job...");

        // List of Kazakhstan cities to monitor
        String[] cities = {"Almaty", "Astana", "Karaganda", "Shymkent"};

        for (String city : cities) {
            try {
                String data = aqicnAdapter.fetchAirQualityData(city);
                if (StringUtils.hasText(data)) {
                    airQualityProducer.publishRawAirQuality(city, data);
                    log.info("Successfully ingested and published air quality data for: {}", city);
                } else {
                    log.warn("No data returned from AQICN for city: {}", city);
                }
            } catch (Exception e) {
                log.error("Error ingesting air quality data for city: {}", city, e);
            }
        }

        log.info("Completed air quality ingestion job.");
    }
}

