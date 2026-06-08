CREATE TABLE alert_rules (
    rule_id             UUID        NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    rule_name           VARCHAR(128) NOT NULL,
    observation_type    VARCHAR(32) NOT NULL,
    region_code         VARCHAR(8),             -- NULL = applies to all regions
    condition           JSONB       NOT NULL,
    severity            VARCHAR(16) NOT NULL,
    cooldown_minutes    INTEGER     NOT NULL DEFAULT 60,
    enabled             BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
