-- Convert to TimescaleDB hypertable, partitioned by observed_at, 1-week chunks
SELECT create_hypertable('observations', 'observed_at', chunk_time_interval => INTERVAL '1 week');

-- Spatial index for geospatial queries (will be enabled after PostGIS is installed)
-- CREATE INDEX idx_observations_location ON observations USING GIST (location);

-- Composite index for common query patterns
CREATE INDEX idx_observations_type_source ON observations (observation_type, data_source, observed_at DESC);
CREATE INDEX idx_observations_region ON observations (region_id, observed_at DESC);

-- GIN index for JSONB measurements queries
CREATE INDEX idx_observations_measurements ON observations USING GIN (measurements);

-- Enable compression on observations older than 30 days
ALTER TABLE observations SET (
    timescaledb.compress,
    timescaledb.compress_segmentby = 'observation_type, region_id',
    timescaledb.compress_orderby = 'observed_at DESC'
);

SELECT add_compression_policy('observations', INTERVAL '30 days');

-- Drop raw observation data older than 1 year
SELECT add_retention_policy('observations', INTERVAL '1 year');
