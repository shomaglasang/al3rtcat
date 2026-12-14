USE `al3rtcat`;

ALTER TABLE datapoints
  ADD COLUMN last_indicator_range_name VARCHAR(100) NULL AFTER enable_alert,
  ADD COLUMN last_indicator_update_at DATETIME NULL AFTER last_indicator_range_name,
  ADD COLUMN notification_count INT UNSIGNED NOT NULL DEFAULT 0 AFTER last_indicator_update_at,
  ADD COLUMN last_notification_sent_at DATETIME NULL AFTER notification_count,
  ADD COLUMN notification_on TINYINT(1) NOT NULL DEFAULT 0 AFTER last_notification_sent_at;
