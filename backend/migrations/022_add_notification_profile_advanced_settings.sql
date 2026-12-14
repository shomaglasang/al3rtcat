USE `al3rtcat`;

ALTER TABLE notification_profiles
  ADD COLUMN notify_on_indicator_changes TINYINT(1) NOT NULL DEFAULT 1 AFTER status,
  ADD COLUMN notify_when_offline TINYINT(1) NOT NULL DEFAULT 0 AFTER notify_on_indicator_changes,
  ADD COLUMN notify_when_online TINYINT(1) NOT NULL DEFAULT 0 AFTER notify_when_offline,
  ADD COLUMN max_notifications INT UNSIGNED NOT NULL DEFAULT 1 AFTER notify_when_online,
  ADD COLUMN notification_interval INT UNSIGNED NOT NULL DEFAULT 30 AFTER max_notifications;

CREATE TABLE IF NOT EXISTS notification_profile_flag_colors (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_notification_profile_flag_color (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_flag_colors_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_dot_colors (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Green','Red','Yellow','Orange','Blue','Grey','Black','White') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_notification_profile_dot_color (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_dot_colors_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS notification_profile_icons (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  notification_profile_id BIGINT UNSIGNED NOT NULL,
  value ENUM('Thumbsup','Thumbsdown','Fire','Rain','Sun','Happyface','Sadface','Normalface') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_notification_profile_icon (notification_profile_id, value),
  CONSTRAINT fk_notification_profile_icons_profile FOREIGN KEY (notification_profile_id) REFERENCES notification_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB;
