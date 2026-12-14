ALTER TABLE dashboards
  ADD COLUMN is_public TINYINT(1) NOT NULL DEFAULT 0 AFTER show_datapoint_indicator_range_name,
  ADD COLUMN slug VARCHAR(50) NULL AFTER is_public,
  ADD UNIQUE KEY uq_dashboards_slug (slug);
