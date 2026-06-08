-- Seed Kazakhstan main regions
INSERT INTO regions (region_code, region_name_kz, region_name_ru, region_name_en, region_type, population) VALUES
('ALM', 'Алматы облысы', 'Алматинская область', 'Almaty Oblast', 'OBLAST', 2000000),
('ALA', 'Алматы қаласы', 'город Алматы', 'Almaty City', 'CITY', 2000000),
('AST', 'Астана қаласы', 'город Астана', 'Astana City', 'CITY', 1200000),
('ARA', 'Арал өңірі', 'Аральский регион', 'Aral Region', 'OBLAST', 100000)
ON CONFLICT (region_code) DO NOTHING;
