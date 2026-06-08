package kz.zher.ingestion.adapter;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;

/**
 * Adapter for AQICN (Air Quality Index China) API.
 * Fetches air quality data for Kazakhstan cities.
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class AqicnAdapter {

    private final RestTemplate restTemplate;

    @Value("${aqicn.api-token:}")
    private String apiToken;

    @Value("${aqicn.api-url:https://api.waqi.info}")
    private String apiUrl;

    /**
     * Fetch air quality data for a specific city.
     *
     * @param city City name (e.g., "Almaty")
     * @return AQI response as a String, or null if fetch fails
     */
    public String fetchAirQualityData(String city) {
        try {
            String url = String.format("%s/feed/%s/?token=%s", apiUrl, city, apiToken);
            log.debug("Fetching air quality data from AQICN for city: {}", city);

            String response = restTemplate.getForObject(url, String.class);
            log.info("Successfully fetched air quality data for {}: {}", city, response);
            return response;
        } catch (RestClientException e) {
            log.error("Failed to fetch air quality data from AQICN for city: {}", city, e);
            return null;
        }
    }
}

