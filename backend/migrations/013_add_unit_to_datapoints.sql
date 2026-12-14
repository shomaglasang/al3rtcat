USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN unit VARCHAR(50) NULL AFTER telemetry_key;
