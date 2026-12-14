USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS device_group_devices (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  device_group_id BIGINT UNSIGNED NOT NULL,
  device_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_device_group_device (device_group_id, device_id),
  KEY idx_device_group_devices_device (device_id),
  CONSTRAINT fk_device_group_devices_group FOREIGN KEY (device_group_id) REFERENCES device_groups(id) ON DELETE CASCADE,
  CONSTRAINT fk_device_group_devices_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS location_device_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  location_id BIGINT UNSIGNED NOT NULL,
  device_group_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_location_device_group (location_id, device_group_id),
  KEY idx_location_device_groups_group (device_group_id),
  CONSTRAINT fk_location_device_groups_location FOREIGN KEY (location_id) REFERENCES locations(id) ON DELETE CASCADE,
  CONSTRAINT fk_location_device_groups_group FOREIGN KEY (device_group_id) REFERENCES device_groups(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS network_locations (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  network_id BIGINT UNSIGNED NOT NULL,
  location_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_network_location (network_id, location_id),
  KEY idx_network_locations_location (location_id),
  CONSTRAINT fk_network_locations_network FOREIGN KEY (network_id) REFERENCES networks(id) ON DELETE CASCADE,
  CONSTRAINT fk_network_locations_location FOREIGN KEY (location_id) REFERENCES locations(id) ON DELETE CASCADE
) ENGINE=InnoDB;
