USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS `device_profiles` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner_id` BIGINT UNSIGNED NOT NULL,
  `name` VARCHAR(160) NOT NULL,
  `description` TEXT NULL,
  `telemetry_retention_period` INT UNSIGNED NOT NULL DEFAULT 7,
  `operational_status_change_max_time` INT UNSIGNED NOT NULL DEFAULT 30,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_device_profiles_owner` (`owner_id`),
  KEY `idx_device_profiles_name` (`name`),
  CONSTRAINT `fk_device_profiles_owner`
    FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT
) ENGINE=InnoDB;
