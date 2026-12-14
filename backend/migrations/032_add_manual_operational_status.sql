USE `al3rtcat`;

ALTER TABLE devices
  MODIFY COLUMN operational_status ENUM('Online','Offline','Unknown','Manual') NOT NULL DEFAULT 'Unknown';
