CREATE TABLE raw_events (
    raw_event_id    UUID            NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    source          VARCHAR(32)     NOT NULL,
    source_type     VARCHAR(32)     NOT NULL,
    ingested_at     TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
    payload         JSONB           NOT NULL,
    processed       BOOLEAN         NOT NULL DEFAULT FALSE,
    processing_error TEXT
);

CREATE INDEX idx_raw_events_source_ingested ON raw_events (source, ingested_at DESC);
CREATE INDEX idx_raw_events_unprocessed ON raw_events (ingested_at) WHERE processed = FALSE;
CREATE INDEX idx_raw_events_payload ON raw_events USING GIN (payload);
