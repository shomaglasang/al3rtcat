USE `al3rtcat`;

ALTER TABLE dashboards
  ADD COLUMN show_datapoint_timestamp TINYINT(1) NOT NULL DEFAULT 1 AFTER hide_panel_description,
  ADD COLUMN show_indicators TINYINT(1) NOT NULL DEFAULT 1 AFTER show_datapoint_timestamp;
