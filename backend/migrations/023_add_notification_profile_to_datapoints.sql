USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN notification_profile_id BIGINT UNSIGNED NULL AFTER indicator_id,
  ADD KEY idx_datapoints_notification_profile (notification_profile_id),
  ADD CONSTRAINT fk_datapoints_notification_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE SET NULL;
