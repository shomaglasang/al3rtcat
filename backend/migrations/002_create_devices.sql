USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS devices (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  type ENUM('Sensor','Controller','Gateway','Probe','Network Device','Others') NOT NULL DEFAULT 'Sensor',
  description VARCHAR(200) NULL,
  status ENUM('Active','Inactive','Pending') NOT NULL DEFAULT 'Active',
  mac_address VARCHAR(64) NULL,
  dev_eui VARCHAR(64) NULL,
  dev_addr VARCHAR(64) NULL,
  operational_status ENUM('Online','Offline','Unknown','Manual') NOT NULL DEFAULT 'Unknown',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_devices_owner (owner_id), KEY idx_devices_name (name),
  CONSTRAINT fk_devices_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;
