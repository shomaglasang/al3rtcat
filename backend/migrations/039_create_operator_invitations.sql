USE `al3rtcat`;

ALTER TABLE users
  ADD COLUMN operator_access ENUM('read_only','read_write') NOT NULL DEFAULT 'read_only' AFTER user_type;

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
