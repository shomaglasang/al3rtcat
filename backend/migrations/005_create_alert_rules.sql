USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS `alert_rules` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner_id` BIGINT UNSIGNED NOT NULL,
  `device_id` BIGINT UNSIGNED NULL,
  `name` VARCHAR(160) NOT NULL,
  `metric` VARCHAR(120) NOT NULL,
  `operator` ENUM('gt','gte','lt','lte','eq','neq','contains','offline') NOT NULL,
  `threshold` VARCHAR(255) NULL,
  `severity` ENUM('info','warning','critical') NOT NULL DEFAULT 'warning',
  `enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_alert_rules_owner` (`owner_id`),
  KEY `idx_alert_rules_device_enabled` (`device_id`, `enabled`),
  CONSTRAINT `fk_alert_rules_owner`
    FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`) ON DELETE RESTRICT,
  CONSTRAINT `fk_alert_rules_device`
    FOREIGN KEY (`device_id`) REFERENCES `devices` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;
