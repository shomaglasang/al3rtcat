USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS `datapoints` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner_id` BIGINT UNSIGNED NOT NULL,
  `device_id` BIGINT UNSIGNED NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `description` VARCHAR(200) NOT NULL,
  `telemetry_key` VARCHAR(120) NOT NULL,
  `status` ENUM('active','inactive') NOT NULL DEFAULT 'active',
  `enable_indicator` TINYINT(1) NOT NULL DEFAULT 0,
  `enable_alert` TINYINT(1) NOT NULL DEFAULT 0,
  `last_indicator_range_name` VARCHAR(100) NULL,
  `last_indicator_update_at` DATETIME NULL,
  `notification_count` INT UNSIGNED NOT NULL DEFAULT 0,
  `last_notification_sent_at` DATETIME NULL,
  `notification_on` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_datapoints_owner` (`owner_id`),
  KEY `idx_datapoints_device` (`device_id`),
  KEY `idx_datapoints_name` (`name`),
  CONSTRAINT `fk_datapoints_owner` FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_datapoints_device` FOREIGN KEY (`device_id`) REFERENCES `devices` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB;
