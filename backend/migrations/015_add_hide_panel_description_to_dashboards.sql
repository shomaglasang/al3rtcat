USE `al3rtcat`;

ALTER TABLE dashboards
  ADD COLUMN hide_panel_description TINYINT(1) NOT NULL DEFAULT 1 AFTER update_interval;
