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
