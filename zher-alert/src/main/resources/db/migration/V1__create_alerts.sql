CREATE TABLE alerts (
    alert_id        UUID            NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    signal_id       UUID            NOT NULL,
    alert_type      VARCHAR(64)     NOT NULL,
    severity        VARCHAR(16)     NOT NULL,
    region_id       INTEGER,
    triggered_at    TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
    resolved_at     TIMESTAMPTZ,
    status          VARCHAR(16)     NOT NULL DEFAULT 'ACTIVE',
    context         JSONB           NOT NULL DEFAULT '{}',
    description     TEXT
);

CREATE INDEX idx_alerts_region_triggered ON alerts (region_id, triggered_at DESC);
CREATE INDEX idx_alerts_status ON alerts (status) WHERE status = 'ACTIVE';
