CREATE DATABASE IF NOT EXISTS `al3rtcat` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE `al3rtcat`;

CREATE TABLE IF NOT EXISTS users (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  email VARCHAR(255) NOT NULL,
  fullname VARCHAR(160) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  address VARCHAR(255) NULL,
  city VARCHAR(120) NULL,
  country VARCHAR(120) NULL,
  mobile_number VARCHAR(40) NULL,
  user_type ENUM('administrator','network_admin','operator') NOT NULL DEFAULT 'network_admin',
  owner_id BIGINT UNSIGNED NULL,
  operator_access ENUM('read_only','read_write') NOT NULL DEFAULT 'read_only',
  status ENUM('active','pending','inactive') NOT NULL DEFAULT 'pending',
  email_verified_at DATETIME NULL,
  last_login DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email),
  KEY idx_users_name (fullname),
  KEY idx_users_status (status),
  KEY idx_users_owner_id (owner_id),
  CONSTRAINT fk_users_owner_id FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS operator_invitations (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  email VARCHAR(255) NOT NULL,
  token_hash CHAR(64) NOT NULL,
  token_value CHAR(64) NOT NULL,
  invited_by BIGINT UNSIGNED NOT NULL,
  expires_at DATETIME NOT NULL,
  accepted_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_operator_invitation_email_pending (email, accepted_at),
  UNIQUE KEY uq_operator_invitation_token (token_hash),
  KEY idx_operator_invitations_invited_by (invited_by),
  CONSTRAINT fk_operator_invitations_invited_by FOREIGN KEY (invited_by) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS user_email_verification_tokens (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  token_hash CHAR(64) NOT NULL,
  expires_at DATETIME NOT NULL,
  verified_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_user_email_verification_token (token_hash),
  KEY idx_user_email_verification_user (user_id),
  CONSTRAINT fk_user_email_verification_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS user_password_reset_tokens (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  token_hash CHAR(64) NOT NULL,
  expires_at DATETIME NOT NULL,
  used_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_user_password_reset_token (token_hash),
  KEY idx_user_password_reset_user (user_id),
  CONSTRAINT fk_user_password_reset_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS device_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(160) NOT NULL,
  description TEXT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_device_groups_owner (owner_id),
  CONSTRAINT fk_device_groups_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS locations (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(160) NOT NULL,
  description TEXT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_locations_owner (owner_id),
  CONSTRAINT fk_locations_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS networks (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(160) NOT NULL,
  description TEXT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_networks_owner (owner_id),
  CONSTRAINT fk_networks_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS location_device_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  location_id BIGINT UNSIGNED NOT NULL,
  device_group_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_location_device_group (location_id, device_group_id),
  KEY idx_location_device_groups_group (device_group_id),
  CONSTRAINT fk_location_device_groups_location FOREIGN KEY (location_id) REFERENCES locations(id) ON DELETE CASCADE,
  CONSTRAINT fk_location_device_groups_group FOREIGN KEY (device_group_id) REFERENCES device_groups(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS network_locations (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  network_id BIGINT UNSIGNED NOT NULL,
  location_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_network_location (network_id, location_id),
  KEY idx_network_locations_location (location_id),
  CONSTRAINT fk_network_locations_network FOREIGN KEY (network_id) REFERENCES networks(id) ON DELETE CASCADE,
  CONSTRAINT fk_network_locations_location FOREIGN KEY (location_id) REFERENCES locations(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS device_profiles (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(160) NOT NULL,
  description TEXT NULL,
  telemetry_retention_period INT UNSIGNED NOT NULL DEFAULT 7,
  operational_status_change_max_time INT UNSIGNED NOT NULL DEFAULT 30,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_device_profiles_owner (owner_id),
  KEY idx_device_profiles_name (name),
  CONSTRAINT fk_device_profiles_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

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
  application_id VARCHAR(64) NULL,
  device_profile_id VARCHAR(64) NULL,
  alertcat_device_profile_id BIGINT UNSIGNED NULL,
  payload_codec VARCHAR(40) NULL,
  last_seen_at DATETIME NULL,
  last_uplink_at DATETIME NULL,
  last_rssi SMALLINT NULL,
  last_snr DECIMAL(6,2) NULL,
  last_battery_level DECIMAL(7,2) NULL,
  operational_status ENUM('Online','Offline','Unknown','Manual') NOT NULL DEFAULT 'Unknown',
  enable_manual_telemetry TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_devices_owner (owner_id),
  KEY idx_devices_name (name),
  KEY idx_devices_dev_eui (dev_eui),
  KEY idx_devices_application_id (application_id),
  KEY idx_devices_alertcat_profile (alertcat_device_profile_id),
  CONSTRAINT fk_devices_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_devices_alertcat_profile FOREIGN KEY (alertcat_device_profile_id) REFERENCES device_profiles(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS device_group_devices (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  device_group_id BIGINT UNSIGNED NOT NULL,
  device_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_device_group_device (device_group_id, device_id),
  KEY idx_device_group_devices_device (device_id),
  CONSTRAINT fk_device_group_devices_group FOREIGN KEY (device_group_id) REFERENCES device_groups(id) ON DELETE CASCADE,
  CONSTRAINT fk_device_group_devices_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS device_telemetry (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  device_id BIGINT UNSIGNED NOT NULL,
  received_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  chirpstack_time DATETIME NULL,
  deduplication_id VARCHAR(64) NULL,
  f_port SMALLINT UNSIGNED NULL,
  raw_payload LONGTEXT NULL,
  decoded_payload_json JSON NULL,
  gateway_id VARCHAR(64) NULL,
  is_manual TINYINT(1) NOT NULL DEFAULT 0,
  rssi SMALLINT NULL,
  snr DECIMAL(6,2) NULL,
  latitude DECIMAL(10,7) NULL,
  longitude DECIMAL(10,7) NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_device_telemetry_deduplication (device_id, deduplication_id),
  KEY idx_device_telemetry_device_received (device_id, received_at),
  KEY idx_device_telemetry_received (received_at),
  CONSTRAINT fk_device_telemetry_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS indicators (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_indicators_owner (owner_id),
  KEY idx_indicators_name (name),
  CONSTRAINT fk_indicators_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notes (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(50) NOT NULL,
  note_text VARCHAR(250) NOT NULL DEFAULT '',
  background_color VARCHAR(25) NOT NULL DEFAULT '',
  colspan INT UNSIGNED NOT NULL DEFAULT 0,
  rowspan INT UNSIGNED NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_notes_owner (owner_id),
  KEY idx_notes_name (name),
  CONSTRAINT fk_notes_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS indicator_ranges (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  indicator_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(50) NOT NULL,
  type ENUM('Boolean','Numeric','List','Text') NOT NULL DEFAULT 'Numeric',
  high_value VARCHAR(255) NOT NULL,
  low_value VARCHAR(255) NOT NULL,
  flag_color ENUM('','Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL DEFAULT '',
  dot_color ENUM('','Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL DEFAULT '',
  icon ENUM('','Thumbsup','Thumbsdown','Fire','Rain','Sun','Happyface','Sadface','Normalface') NOT NULL DEFAULT '',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_indicator_ranges_indicator (indicator_id),
  CONSTRAINT fk_indicator_ranges_indicator FOREIGN KEY (indicator_id) REFERENCES indicators(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS datapoints (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  device_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NOT NULL,
  telemetry_key VARCHAR(120) NOT NULL,
  unit VARCHAR(50) NULL,
  indicator_id BIGINT UNSIGNED NULL,
  notification_profile_id BIGINT UNSIGNED NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  enable_indicator TINYINT(1) NOT NULL DEFAULT 0,
  enable_alert TINYINT(1) NOT NULL DEFAULT 0,
  show_notification_icon TINYINT(1) NOT NULL DEFAULT 0,
  enable_graph_history TINYINT(1) NOT NULL DEFAULT 0,
  last_indicator_range_name VARCHAR(100) NULL,
  last_indicator_update_at DATETIME NULL,
  notification_count INT UNSIGNED NOT NULL DEFAULT 0,
  last_notification_sent_at DATETIME NULL,
  notification_on TINYINT(1) NOT NULL DEFAULT 0,
  acked_at DATETIME NULL,
  acked_by BIGINT UNSIGNED NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_datapoints_owner (owner_id),
  KEY idx_datapoints_device (device_id),
  KEY idx_datapoints_name (name),
  KEY idx_datapoints_indicator (indicator_id),
  KEY idx_datapoints_notification_profile (notification_profile_id),
  KEY idx_datapoints_acked_by (acked_by),
  CONSTRAINT fk_datapoints_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_datapoints_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE RESTRICT,
  CONSTRAINT fk_datapoints_indicator FOREIGN KEY (indicator_id) REFERENCES indicators(id) ON DELETE SET NULL,
  CONSTRAINT fk_datapoints_acked_by FOREIGN KEY (acked_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS panels (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NULL,
  status ENUM('Active','Inactive') NOT NULL DEFAULT 'Active',
  max_rows INT UNSIGNED NOT NULL DEFAULT 1,
  max_columns INT UNSIGNED NOT NULL DEFAULT 1,
  show_statistics TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_panels_owner (owner_id),
  KEY idx_panels_name (name),
  CONSTRAINT fk_panels_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS panel_elements (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  panel_id BIGINT UNSIGNED NOT NULL,
  datapoint_id BIGINT UNSIGNED NULL,
  note_id BIGINT UNSIGNED NULL,
  `row_number` INT UNSIGNED NOT NULL,
  `column_number` INT UNSIGNED NOT NULL,
  display_name VARCHAR(100) NOT NULL,
  show_value TINYINT(1) NOT NULL DEFAULT 1,
  show_indicators TINYINT(1) NOT NULL DEFAULT 1,
  colspan INT UNSIGNED NOT NULL DEFAULT 1,
  rowspan INT UNSIGNED NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_panel_elements_position (panel_id, `row_number`, `column_number`),
  KEY idx_panel_elements_datapoint (datapoint_id),
  KEY idx_panel_elements_note (note_id),
  CONSTRAINT fk_panel_elements_panel FOREIGN KEY (panel_id) REFERENCES panels(id) ON DELETE CASCADE,
  CONSTRAINT fk_panel_elements_datapoint FOREIGN KEY (datapoint_id) REFERENCES datapoints(id) ON DELETE RESTRICT,
  CONSTRAINT fk_panel_elements_note FOREIGN KEY (note_id) REFERENCES notes(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dashboards (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  is_default TINYINT(1) NOT NULL DEFAULT 0,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  update_interval INT UNSIGNED NOT NULL DEFAULT 180,
  hide_panel_description TINYINT(1) NOT NULL DEFAULT 1,
  show_datapoint_timestamp TINYINT(1) NOT NULL DEFAULT 1,
  show_indicators TINYINT(1) NOT NULL DEFAULT 1,
  show_datapoint_value TINYINT(1) NOT NULL DEFAULT 1,
  show_datapoint_indicator_range_name TINYINT(1) NOT NULL DEFAULT 0,
  is_public TINYINT(1) NOT NULL DEFAULT 0,
  slug VARCHAR(50) NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_dashboards_owner (owner_id),
  KEY idx_dashboards_owner_status (owner_id, status),
  UNIQUE KEY uq_dashboards_slug (slug),
  CONSTRAINT fk_dashboards_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dashboard_panels (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  dashboard_id BIGINT UNSIGNED NOT NULL,
  panel_id BIGINT UNSIGNED NOT NULL,
  display_order INT UNSIGNED NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_dashboard_panels_panel (dashboard_id, panel_id),
  KEY idx_dashboard_panels_order (dashboard_id, display_order),
  CONSTRAINT fk_dashboard_panels_dashboard FOREIGN KEY (dashboard_id) REFERENCES dashboards(id) ON DELETE CASCADE,
  CONSTRAINT fk_dashboard_panels_panel FOREIGN KEY (panel_id) REFERENCES panels(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS system_settings (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  setting_key VARCHAR(100) NOT NULL,
  setting_value TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_system_settings_key (setting_key)
) ENGINE=InnoDB;

INSERT INTO system_settings (setting_key, setting_value)
VALUES ('enable_public_dashboard_search', 1)
ON DUPLICATE KEY UPDATE setting_key = VALUES(setting_key);

CREATE TABLE IF NOT EXISTS contacts (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  shortname VARCHAR(100) NOT NULL,
  fullname VARCHAR(200) NOT NULL,
  email_address VARCHAR(254) NOT NULL,
  mobile_number VARCHAR(32) NULL,
  whatsapp_number VARCHAR(32) NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_contacts_owner (owner_id), KEY idx_contacts_name (owner_id, fullname),
  CONSTRAINT fk_contacts_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS contact_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  group_name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_contact_groups_owner (owner_id), KEY idx_contact_groups_name (owner_id, group_name),
  CONSTRAINT fk_contact_groups_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS contact_group_contacts (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  contact_group_id BIGINT UNSIGNED NOT NULL,
  contact_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_contact_group_contact (contact_group_id, contact_id),
  KEY idx_contact_group_contacts_contact (contact_id),
  CONSTRAINT fk_contact_group_contacts_group FOREIGN KEY (contact_group_id) REFERENCES contact_groups(id) ON DELETE CASCADE,
  CONSTRAINT fk_contact_group_contacts_contact FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS periods (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_periods_owner (owner_id), KEY idx_periods_name (owner_id, name),
  CONSTRAINT fk_periods_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS period_day_times (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  period_id BIGINT UNSIGNED NOT NULL,
  day ENUM('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday') NOT NULL,
  start_time TIME NOT NULL,
  end_time TIME NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_period_day_times_period (period_id),
  CONSTRAINT fk_period_day_times_period FOREIGN KEY (period_id) REFERENCES periods(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profiles (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(100) NOT NULL,
  description VARCHAR(200) NULL,
  period_id BIGINT UNSIGNED NULL,
  status ENUM('active','inactive') NOT NULL DEFAULT 'active',
  notify_on_indicator_changes TINYINT(1) NOT NULL DEFAULT 1,
  notify_when_offline TINYINT(1) NOT NULL DEFAULT 0,
  notify_when_online TINYINT(1) NOT NULL DEFAULT 0,
  max_notifications INT UNSIGNED NOT NULL DEFAULT 1,
  notification_interval INT UNSIGNED NOT NULL DEFAULT 30,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id), KEY idx_notification_profiles_owner (owner_id), KEY idx_notification_profiles_period (period_id),
  CONSTRAINT fk_notification_profiles_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_notification_profiles_period FOREIGN KEY (period_id) REFERENCES periods(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_flag_colors (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_notification_profile_flag_color (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_flag_colors_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_dot_colors (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_notification_profile_dot_color (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_dot_colors_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_icons (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Thumbsup','Thumbsdown','Fire','Rain','Sun','Happyface','Sadface','Normalface') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_notification_profile_icon (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_icons_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_contact_groups (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  contact_group_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id), UNIQUE KEY uq_notification_profile_group (notification_profile_id, contact_group_id),
  KEY idx_notification_profile_groups_group (contact_group_id),
  CONSTRAINT fk_notification_profile_groups_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_notification_profile_groups_group FOREIGN KEY (contact_group_id) REFERENCES contact_groups(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

ALTER TABLE datapoints
  ADD CONSTRAINT fk_datapoints_notification_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE SET NULL;

CREATE TABLE IF NOT EXISTS alert_rules (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  device_id BIGINT UNSIGNED NULL,
  name VARCHAR(160) NOT NULL,
  metric VARCHAR(120) NOT NULL,
  operator ENUM('gt','gte','lt','lte','eq','neq','contains','offline') NOT NULL,
  threshold VARCHAR(255) NULL,
  severity ENUM('info','warning','critical') NOT NULL DEFAULT 'warning',
  enabled TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_alert_rules_owner (owner_id),
  KEY idx_alert_rules_device_enabled (device_id, enabled),
  CONSTRAINT fk_alert_rules_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_alert_rules_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS alerts (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  owner_id BIGINT UNSIGNED NOT NULL,
  device_id BIGINT UNSIGNED NOT NULL,
  datapoint_id BIGINT UNSIGNED NULL,
  notification_profile_id BIGINT UNSIGNED NULL,
  device_name VARCHAR(160) NOT NULL DEFAULT '',
  device_operational_status ENUM('Online','Offline','Unknown') NOT NULL DEFAULT 'Unknown',
  datapoint_name VARCHAR(160) NOT NULL DEFAULT '',
  datapoint_value TEXT NULL,
  event_name VARCHAR(32) NOT NULL DEFAULT '',
  indicator_range_name VARCHAR(160) NULL,
  contact_group_names TEXT NULL,
  alert_rule_id BIGINT UNSIGNED NULL,
  severity ENUM('info','warning','critical') NOT NULL DEFAULT 'warning',
  message VARCHAR(500) NOT NULL,
  status ENUM('active','acknowledged','resolved') NOT NULL DEFAULT 'active',
  triggered_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  acknowledged_at DATETIME NULL,
  acknowledged_by BIGINT UNSIGNED NULL,
  resolved_at DATETIME NULL,
  deduplication_key VARCHAR(191) NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_alerts_owner_status (owner_id, status),
  KEY idx_alerts_device_status (device_id, status),
  KEY idx_alerts_datapoint (datapoint_id),
  KEY idx_alerts_notification_profile (notification_profile_id),
  KEY idx_alerts_triggered_at (triggered_at),
  KEY idx_alerts_deduplication (deduplication_key),
  CONSTRAINT fk_alerts_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT,
  CONSTRAINT fk_alerts_device FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE,
  CONSTRAINT fk_alerts_datapoint FOREIGN KEY (datapoint_id) REFERENCES datapoints(id) ON DELETE SET NULL,
  CONSTRAINT fk_alerts_notification_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE SET NULL,
  CONSTRAINT fk_alerts_rule FOREIGN KEY (alert_rule_id) REFERENCES alert_rules(id) ON DELETE SET NULL,
  CONSTRAINT fk_alerts_acknowledged_by FOREIGN KEY (acknowledged_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;
