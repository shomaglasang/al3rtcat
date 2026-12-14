USE `al3rtcat`;

ALTER TABLE dashboards
  ADD COLUMN show_datapoint_indicator_range_name TINYINT(1) NOT NULL DEFAULT 0 AFTER show_datapoint_value;
