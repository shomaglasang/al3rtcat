USE `al3rtcat`;

ALTER TABLE devices
  ADD COLUMN enable_manual_telemetry TINYINT(1) NOT NULL DEFAULT 0 AFTER operational_status;

ALTER TABLE device_telemetry
  ADD COLUMN is_manual TINYINT(1) NOT NULL DEFAULT 0 AFTER gateway_id;
