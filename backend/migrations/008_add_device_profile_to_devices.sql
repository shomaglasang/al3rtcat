USE `al3rtcat`;

ALTER TABLE `devices`
  ADD COLUMN `alertcat_device_profile_id` BIGINT UNSIGNED NULL AFTER `device_profile_id`,
  ADD KEY `idx_devices_alertcat_profile` (`alertcat_device_profile_id`),
  ADD CONSTRAINT `fk_devices_alertcat_profile`
    FOREIGN KEY (`alertcat_device_profile_id`) REFERENCES `device_profiles` (`id`) ON DELETE RESTRICT;
