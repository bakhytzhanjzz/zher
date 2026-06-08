CREATE TABLE observations (
    observation_id      UUID            NOT NULL DEFAULT gen_random_uuid(),
    source_event_id     UUID            NOT NULL,
    observation_type    VARCHAR(32)     NOT NULL,
    data_source         VARCHAR(32)     NOT NULL,
    observed_at         TIMESTAMPTZ     NOT NULL,
    processed_at        TIMESTAMPTZ     NOT NULL DEFAULT NOW(),

    region_id           INTEGER         REFERENCES regions(region_id),
    city_name           VARCHAR(128),
    -- location            GEOMETRY(Point, 4326),  -- Will be enabled after PostGIS is installed
    location_coords     VARCHAR(64),  -- Temporary: latitude,longitude

    measurements        JSONB           NOT NULL DEFAULT '{}',
    severity            VARCHAR(16),
    quality_flag        VARCHAR(16)     NOT NULL DEFAULT 'GOOD',
    metadata            JSONB           DEFAULT '{}',

    CONSTRAINT pk_observations PRIMARY KEY (observation_id, observed_at)
);
