USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS notification_profiles (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NULL,
  period_id BIGINT UNSIGNED NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_notification_profiles_owner (owner_id),
  KEY idx_notification_profiles_period (period_id),
  CONSTRAINT fk_notification_profiles_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_notification_profiles_period FOREIGN KEY (period_id) REFERENCES periods(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_contact_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  contact_group_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_notification_profile_group (notification_profile_id, contact_group_id),
  KEY idx_notification_profile_groups_group (contact_group_id),
  CONSTRAINT fk_notification_profile_groups_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_notification_profile_groups_group FOREIGN KEY (contact_group_id) REFERENCES contact_groups(id) ON DELETE RESTRICT
) ENGINE=InnoDB;
