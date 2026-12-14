USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS `device_telemetry` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `device_id` BIGINT UNSIGNED NOT NULL,
  `received_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `chirpstack_time` DATETIME NULL,
  `deduplication_id` VARCHAR(64) NULL,
  `f_port` SMALLINT UNSIGNED NULL,
  `raw_payload` LONGTEXT NULL,
  `decoded_payload_json` JSON NULL,
  `gateway_id` VARCHAR(64) NULL,
  `rssi` SMALLINT NULL,
  `snr` DECIMAL(6,2) NULL,
  `latitude` DECIMAL(10,7) NULL,
  `longitude` DECIMAL(10,7) NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_device_telemetry_deduplication` (`device_id`, `deduplication_id`),
  KEY `idx_device_telemetry_device_received` (`device_id`, `received_at`),
  KEY `idx_device_telemetry_received` (`received_at`),
  CONSTRAINT `fk_device_telemetry_device`
    FOREIGN KEY (`device_id`) REFERENCES `devices` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB;
