USE `al3rtcat`;

ALTER TABLE dashboards
  ADD COLUMN show_datapoint_value TINYINT(1) NOT NULL DEFAULT 1 AFTER show_indicators;
