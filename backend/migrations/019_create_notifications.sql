USE `al3rtcat`;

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
  PRIMARY KEY (id),
  KEY idx_contacts_owner (owner_id),
  KEY idx_contacts_name (owner_id, fullname),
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
  PRIMARY KEY (id),
  KEY idx_contact_groups_owner (owner_id),
  KEY idx_contact_groups_name (owner_id, group_name),
  CONSTRAINT fk_contact_groups_owner FOREIGN KEY (owner_id) REFERENCES users(id) ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS contact_group_contacts (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  contact_group_id BIGINT UNSIGNED NOT NULL,
  contact_id BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_contact_group_contact (contact_group_id, contact_id),
  KEY idx_contact_group_contacts_contact (contact_id),
  CONSTRAINT fk_contact_group_contacts_group FOREIGN KEY (contact_group_id) REFERENCES contact_groups(id) ON DELETE CASCADE,
  CONSTRAINT fk_contact_group_contacts_contact FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE RESTRICT
) ENGINE=InnoDB;
