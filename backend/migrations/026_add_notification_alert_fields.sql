USE `al3rtcat`;

ALTER TABLE alerts
  ADD COLUMN datapoint_id BIGINT UNSIGNED NULL AFTER device_id,
  ADD COLUMN notification_profile_id BIGINT UNSIGNED NULL AFTER datapoint_id,
  ADD COLUMN device_name VARCHAR(160) NOT NULL DEFAULT '' AFTER notification_profile_id,
  ADD COLUMN device_operational_status ENUM('Online','Offline','Unknown') NOT NULL DEFAULT 'Unknown' AFTER device_name,
  ADD COLUMN datapoint_name VARCHAR(160) NOT NULL DEFAULT '' AFTER device_operational_status,
  ADD COLUMN datapoint_value TEXT NULL AFTER datapoint_name,
  ADD COLUMN event_name VARCHAR(32) NOT NULL DEFAULT '' AFTER datapoint_value,
  ADD COLUMN indicator_range_name VARCHAR(160) NULL AFTER event_name,
  ADD COLUMN contact_group_names TEXT NULL AFTER indicator_range_name,
  ADD KEY idx_alerts_datapoint (datapoint_id),
  ADD KEY idx_alerts_notification_profile (notification_profile_id),
  ADD CONSTRAINT fk_alerts_datapoint FOREIGN KEY (datapoint_id) REFERENCES datapoints(id) ON DELETE SET NULL,
  ADD CONSTRAINT fk_alerts_notification_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE SET NULL;
