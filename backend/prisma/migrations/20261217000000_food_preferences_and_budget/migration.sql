-- Perfil alimentario: dieta, alergias y lo que cada usuario evita (de la lista
-- o escrito por él). La colación ignora mayúsculas y tildes al comparar.
CREATE TABLE `user_food_preferences` (
    `preference_id` INTEGER NOT NULL AUTO_INCREMENT,
    `user_id` INTEGER NOT NULL,
    `label` VARCHAR(60) NOT NULL,
    `created_at` TIMESTAMP(0) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`preference_id`),
    UNIQUE INDEX `uq_user_food_preference` (`user_id`, `label`),
    CONSTRAINT `fk_user_food_preferences_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Presupuesto en bolivianos de cada petición; NULL si el usuario no puso uno.
ALTER TABLE `assistant_requests` ADD COLUMN `budget` DECIMAL(10, 2) NULL;
