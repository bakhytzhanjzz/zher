CREATE TABLE regions (
    region_id       SERIAL          PRIMARY KEY,
    region_code     VARCHAR(8)      NOT NULL UNIQUE,
    region_name_kz  VARCHAR(128)    NOT NULL,
    region_name_ru  VARCHAR(128)    NOT NULL,
    region_name_en  VARCHAR(128)    NOT NULL,
    region_type     VARCHAR(32)     NOT NULL,  -- OBLAST | CITY | DISTRICT
    parent_code     VARCHAR(8)      REFERENCES regions(region_code),
    -- boundary        GEOMETRY(MultiPolygon, 4326),  -- Will be enabled after PostGIS is installed
    -- centroid        GEOMETRY(Point, 4326),         -- Will be enabled after PostGIS is installed
    boundary_wkt    TEXT,  -- Temporary: WKT format for boundary
    centroid_coords VARCHAR(64),    -- Temporary: latitude,longitude
    population      INTEGER
);

-- PostGIS indexes will be created after PostGIS extension is installed
-- CREATE INDEX idx_regions_boundary ON regions USING GIST (boundary);
-- CREATE INDEX idx_regions_centroid ON regions USING GIST (centroid);
