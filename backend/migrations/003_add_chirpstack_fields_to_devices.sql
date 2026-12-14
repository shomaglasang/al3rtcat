USE `al3rtcat`;

ALTER TABLE `devices`
  ADD COLUMN `application_id` VARCHAR(64) NULL AFTER `dev_addr`,
  ADD COLUMN `device_profile_id` VARCHAR(64) NULL AFTER `application_id`,
  ADD COLUMN `payload_codec` VARCHAR(40) NULL AFTER `device_profile_id`,
  ADD COLUMN `last_seen_at` DATETIME NULL AFTER `payload_codec`,
  ADD COLUMN `last_uplink_at` DATETIME NULL AFTER `last_seen_at`,
  ADD COLUMN `last_rssi` SMALLINT NULL AFTER `last_uplink_at`,
  ADD COLUMN `last_snr` DECIMAL(6,2) NULL AFTER `last_rssi`,
  ADD COLUMN `last_battery_level` DECIMAL(7,2) NULL AFTER `last_snr`,
  ADD KEY `idx_devices_dev_eui` (`dev_eui`),
  ADD KEY `idx_devices_application_id` (`application_id`);
