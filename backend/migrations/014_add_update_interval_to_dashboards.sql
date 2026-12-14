USE `al3rtcat`;

ALTER TABLE dashboards
  ADD COLUMN update_interval INT UNSIGNED NOT NULL DEFAULT 180 AFTER status;
