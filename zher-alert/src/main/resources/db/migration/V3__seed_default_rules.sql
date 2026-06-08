INSERT INTO alert_rules (rule_name, observation_type, region_code, condition, severity, cooldown_minutes) VALUES
('Almaty High AQI Alert', 'AIR_QUALITY', 'ALA', '{"metric": "aqi", "operator": "GT", "threshold": 150, "consecutive_readings": 3, "window_minutes": 60}'::jsonb, 'HIGH', 180),
('Almaty Region Seismic Cluster Alert', 'SEISMIC', 'ALM', '{"metric": "magnitude", "operator": "GT", "threshold": 4.5, "consecutive_readings": 2, "window_minutes": 1440}'::jsonb, 'CRITICAL', 60),
('Steppe Fire Expansion Warning', 'FIRE', NULL, '{"metric": "expansion_rate", "operator": "GT", "threshold": 200}'::jsonb, 'WARNING', 120);
