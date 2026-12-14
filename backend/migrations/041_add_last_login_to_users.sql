USE `al3rtcat`;

ALTER TABLE users
  ADD COLUMN last_login DATETIME NULL AFTER email_verified_at;
