-- phpMyAdmin SQL Dump
-- version 4.9.7
-- https://www.phpmyadmin.net/
--
-- Хост: localhost
-- Время создания: Июн 17 2026 г., 22:21
-- Версия сервера: 5.7.21-20-beget-5.7.21-20-1-log
-- Версия PHP: 5.6.40

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
SET AUTOCOMMIT = 0;
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- База данных: `j91655jq_mas`
--

DELIMITER $$
--
-- Процедуры
--
DROP PROCEDURE IF EXISTS `sp_cancel_booking`$$
CREATE DEFINER=`j91655jq_mas`@`localhost` PROCEDURE `sp_cancel_booking` (IN `p_booking_ref` VARCHAR(10), OUT `p_msg` VARCHAR(200))   BEGIN
  DECLARE v_id INT UNSIGNED;
  DECLARE v_status VARCHAR(20);
  SELECT id, status INTO v_id, v_status FROM bookings WHERE booking_ref=p_booking_ref LIMIT 1;
  IF v_id IS NULL THEN
    SET p_msg = 'Бронирование не найдено';
  ELSEIF v_status IN ('cancelled','refunded') THEN
    SET p_msg = 'Бронирование уже отменено';
  ELSE
    UPDATE bookings SET status='cancelled' WHERE id=v_id;
    UPDATE payments SET status='refunded'  WHERE booking_id=v_id AND status='completed';
    SET p_msg = 'Бронирование отменено, возврат инициирован';
  END IF;
END$$

DROP PROCEDURE IF EXISTS `sp_create_booking`$$
CREATE DEFINER=`j91655jq_mas`@`localhost` PROCEDURE `sp_create_booking` (IN `p_passenger_id` INT UNSIGNED, IN `p_flight_id` INT UNSIGNED, IN `p_seat_class` VARCHAR(10), IN `p_promo_code` VARCHAR(30), OUT `p_booking_ref` VARCHAR(10), OUT `p_final_price` DECIMAL(10,2), OUT `p_msg` VARCHAR(200))   BEGIN
  DECLARE v_base_price     DECIMAL(10,2) DEFAULT 0;
  DECLARE v_cat_discount   DECIMAL(5,2)  DEFAULT 0;
  DECLARE v_promo_discount DECIMAL(5,2)  DEFAULT 0;
  DECLARE v_total_discount DECIMAL(5,2)  DEFAULT 0;
  DECLARE v_promo_id       INT UNSIGNED  DEFAULT NULL;
  DECLARE v_avail          SMALLINT      DEFAULT 0;

  SELECT IF(p_seat_class='economy', economy_available, business_available)
  INTO v_avail FROM vw_available_seats WHERE flight_id = p_flight_id;

  IF v_avail IS NULL OR v_avail = 0 THEN
    SET p_msg = 'Нет доступных мест', p_booking_ref = NULL, p_final_price = 0;
  ELSE
    SELECT IF(p_seat_class='economy', economy_price, business_price)
    INTO v_base_price FROM flights WHERE id = p_flight_id;

    SELECT COALESCE(pc.discount_pct,0) INTO v_cat_discount
    FROM passengers p
    LEFT JOIN passenger_categories pc ON pc.id = p.category_id
    WHERE p.id = p_passenger_id;

    IF p_promo_code IS NOT NULL AND p_promo_code != '' THEN
      SELECT id, discount_pct INTO v_promo_id, v_promo_discount
      FROM promo_codes
      WHERE code = p_promo_code AND is_active=1
        AND CURDATE() BETWEEN valid_from AND valid_to
        AND used_count < max_uses LIMIT 1;
      IF v_promo_id IS NOT NULL THEN
        UPDATE promo_codes SET used_count = used_count+1 WHERE id = v_promo_id;
      END IF;
    END IF;

    SET v_total_discount = LEAST(v_cat_discount + v_promo_discount, 90.00);
    SET p_final_price    = ROUND(v_base_price * (1 - v_total_discount/100), 2);
    SET p_booking_ref    = CONCAT(UPPER(SUBSTRING(MD5(RAND()),1,2)), FLOOR(100000+RAND()*899999));

    INSERT INTO bookings
      (booking_ref,passenger_id,flight_id,seat_class,base_price,discount_pct,final_price,promo_code_id,status)
    VALUES
      (p_booking_ref,p_passenger_id,p_flight_id,p_seat_class,v_base_price,v_total_discount,p_final_price,v_promo_id,'confirmed');

    SET p_msg = 'Бронирование успешно создано';
  END IF;
END$$

DROP PROCEDURE IF EXISTS `sp_search_flights`$$
CREATE DEFINER=`j91655jq_mas`@`localhost` PROCEDURE `sp_search_flights` (IN `p_origin_iata` CHAR(3), IN `p_dest_iata` CHAR(3), IN `p_date` DATE, IN `p_seat_class` VARCHAR(10))   BEGIN
  SELECT vf.*, va.economy_available, va.business_available
  FROM vw_flights_full vf
  JOIN vw_available_seats va ON va.flight_id = vf.id
  WHERE vf.origin_iata = p_origin_iata
    AND vf.dest_iata   = p_dest_iata
    AND DATE(vf.departure_time) = p_date
    AND vf.status = 'scheduled'
    AND (
      (p_seat_class = 'economy'  AND va.economy_available  > 0) OR
      (p_seat_class = 'business' AND va.business_available > 0) OR
       p_seat_class IS NULL OR p_seat_class = ''
    )
  ORDER BY vf.departure_time;
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Структура таблицы `aircraft`
--
-- Создание: Июн 16 2026 г., 07:22
-- Последнее обновление: Июн 16 2026 г., 07:26
--

DROP TABLE IF EXISTS `aircraft`;
CREATE TABLE `aircraft` (
  `id` int(10) UNSIGNED NOT NULL,
  `registration` varchar(20) NOT NULL,
  `aircraft_type_id` int(10) UNSIGNED NOT NULL,
  `year_manufactured` year(4) DEFAULT NULL,
  `status` enum('active','maintenance','retired') NOT NULL DEFAULT 'active'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `aircraft`
--

INSERT INTO `aircraft` (`id`, `registration`, `aircraft_type_id`, `year_manufactured`, `status`) VALUES
(1, 'RA-73001', 1, 2018, 'active'),
(2, 'RA-73002', 1, 2019, 'active'),
(3, 'RA-32001', 2, 2020, 'active'),
(4, 'RA-32002', 2, 2021, 'active'),
(5, 'RA-89001', 3, 2017, 'active'),
(6, 'RA-89002', 3, 2018, 'active'),
(7, 'RA-77001', 4, 2016, 'active'),
(8, 'RA-21001', 5, 2022, 'active');

-- --------------------------------------------------------

--
-- Структура таблицы `aircraft_types`
--
-- Создание: Июн 16 2026 г., 07:22
-- Последнее обновление: Июн 16 2026 г., 07:26
--

DROP TABLE IF EXISTS `aircraft_types`;
CREATE TABLE `aircraft_types` (
  `id` int(10) UNSIGNED NOT NULL,
  `model` varchar(80) NOT NULL,
  `manufacturer` varchar(80) NOT NULL,
  `capacity` smallint(5) UNSIGNED NOT NULL,
  `cruise_speed` smallint(5) UNSIGNED DEFAULT NULL COMMENT 'km/h'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `aircraft_types`
--

INSERT INTO `aircraft_types` (`id`, `model`, `manufacturer`, `capacity`, `cruise_speed`) VALUES
(1, 'Boeing 737-800', 'Boeing', 162, 842),
(2, 'Airbus A320neo', 'Airbus', 165, 833),
(3, 'Sukhoi Superjet 100', 'Sukhoi', 98, 830),
(4, 'Boeing 777-300ER', 'Boeing', 386, 905),
(5, 'Airbus A321', 'Airbus', 220, 840);

-- --------------------------------------------------------

--
-- Структура таблицы `airports`
--
-- Создание: Июн 16 2026 г., 07:22
-- Последнее обновление: Июн 16 2026 г., 07:26
--

DROP TABLE IF EXISTS `airports`;
CREATE TABLE `airports` (
  `id` int(10) UNSIGNED NOT NULL,
  `city_id` int(10) UNSIGNED NOT NULL,
  `name` varchar(150) NOT NULL,
  `iata_code` char(3) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `airports`
--

INSERT INTO `airports` (`id`, `city_id`, `name`, `iata_code`) VALUES
(1, 1, 'Международный аэропорт Шереметьево', 'SVO'),
(2, 2, 'Аэропорт Пулково', 'LED'),
(3, 3, 'Аэропорт Толмачёво', 'OVB'),
(4, 4, 'Аэропорт Кольцово', 'SVX'),
(5, 5, 'Международный аэропорт Сочи', 'AER'),
(6, 6, 'Международный аэропорт Казань', 'KZN'),
(7, 7, 'Международный аэропорт Владивосток', 'VVO'),
(8, 8, 'Аэропорт Пашковский', 'KRR');

-- --------------------------------------------------------

--
-- Структура таблицы `baggage`
--
-- Создание: Июн 16 2026 г., 07:24
--

DROP TABLE IF EXISTS `baggage`;
CREATE TABLE `baggage` (
  `id` int(10) UNSIGNED NOT NULL,
  `booking_id` int(10) UNSIGNED NOT NULL,
  `weight_kg` decimal(5,2) NOT NULL,
  `type` enum('cabin','checked','oversized') NOT NULL DEFAULT 'checked',
  `fee` decimal(8,2) NOT NULL DEFAULT '0.00'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

-- --------------------------------------------------------

--
-- Структура таблицы `bookings`
--
-- Создание: Июн 16 2026 г., 07:24
-- Последнее обновление: Июн 16 2026 г., 14:33
--

DROP TABLE IF EXISTS `bookings`;
CREATE TABLE `bookings` (
  `id` int(10) UNSIGNED NOT NULL,
  `booking_ref` varchar(10) NOT NULL,
  `passenger_id` int(10) UNSIGNED NOT NULL,
  `flight_id` int(10) UNSIGNED NOT NULL,
  `seat_class` enum('economy','business') NOT NULL DEFAULT 'economy',
  `seat_number` varchar(5) DEFAULT NULL,
  `base_price` decimal(10,2) NOT NULL,
  `discount_pct` decimal(5,2) NOT NULL DEFAULT '0.00',
  `final_price` decimal(10,2) NOT NULL,
  `promo_code_id` int(10) UNSIGNED DEFAULT NULL,
  `status` enum('pending','confirmed','checked_in','cancelled','refunded') NOT NULL DEFAULT 'pending',
  `booked_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `bookings`
--

INSERT INTO `bookings` (`id`, `booking_ref`, `passenger_id`, `flight_id`, `seat_class`, `seat_number`, `base_price`, `discount_pct`, `final_price`, `promo_code_id`, `status`, `booked_at`) VALUES
(1, 'FD736423', 1, 1, 'economy', NULL, '4500.00', '25.00', '3375.00', 1, 'confirmed', '2026-06-16 14:22:51'),
(2, '0A921207', 2, 16, 'economy', NULL, '17900.00', '20.00', '14320.00', 1, 'confirmed', '2026-06-16 14:25:29'),
(3, 'C4430090', 3, 2, 'economy', NULL, '4500.00', '10.00', '4050.00', 1, 'confirmed', '2026-06-16 14:33:43');

--
-- Триггеры `bookings`
--
DROP TRIGGER IF EXISTS `tr_award_loyalty`;
DELIMITER $$
CREATE TRIGGER `tr_award_loyalty` AFTER UPDATE ON `bookings` FOR EACH ROW BEGIN
  IF NEW.status='confirmed' AND OLD.status!='confirmed' THEN
    UPDATE passengers SET loyalty_pts=loyalty_pts+FLOOR(NEW.final_price/10) WHERE id=NEW.passenger_id;
  END IF;
END
$$
DELIMITER ;
DROP TRIGGER IF EXISTS `tr_revoke_loyalty`;
DELIMITER $$
CREATE TRIGGER `tr_revoke_loyalty` AFTER UPDATE ON `bookings` FOR EACH ROW BEGIN
  IF NEW.status='cancelled' AND OLD.status='confirmed' THEN
    UPDATE passengers SET loyalty_pts=GREATEST(0,loyalty_pts-FLOOR(NEW.final_price/10)) WHERE id=NEW.passenger_id;
  END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Структура таблицы `cities`
--
-- Создание: Июн 16 2026 г., 07:22
-- Последнее обновление: Июн 16 2026 г., 13:10
--

DROP TABLE IF EXISTS `cities`;
CREATE TABLE `cities` (
  `id` int(10) UNSIGNED NOT NULL,
  `name` varchar(100) NOT NULL,
  `country` varchar(100) NOT NULL,
  `iata_code` char(3) NOT NULL,
  `timezone` varchar(50) NOT NULL DEFAULT 'UTC',
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `cities`
--

INSERT INTO `cities` (`id`, `name`, `country`, `iata_code`, `timezone`, `created_at`) VALUES
(1, 'Москва', 'Россия', 'SVO', 'Europe/Moscow', '2026-06-16 07:26:32'),
(2, 'Санкт-Петербург', 'Россия', 'LED', 'Europe/Moscow', '2026-06-16 07:26:32'),
(3, 'Новосибирск', 'Россия', 'OVB', 'Asia/Novosibirsk', '2026-06-16 07:26:32'),
(4, 'Екатеринбург', 'Россия', 'SVX', 'Asia/Yekaterinburg', '2026-06-16 07:26:32'),
(5, 'Сочи', 'Россия', 'AER', 'Europe/Moscow', '2026-06-16 07:26:32'),
(6, 'Казань', 'Россия', 'KZN', 'Europe/Moscow', '2026-06-16 07:26:32'),
(7, 'Владивосток', 'Россия', 'VVO', 'Asia/Vladivostok', '2026-06-16 07:26:32'),
(8, 'Краснодар', 'Россия', 'KRR', 'Europe/Moscow', '2026-06-16 07:26:32'),
(9, 'Уфа', 'Россия', 'UFA', 'UTC', '2026-06-16 13:06:31');

-- --------------------------------------------------------

--
-- Структура таблицы `flights`
--
-- Создание: Июн 16 2026 г., 07:23
-- Последнее обновление: Июн 16 2026 г., 13:25
--

DROP TABLE IF EXISTS `flights`;
CREATE TABLE `flights` (
  `id` int(10) UNSIGNED NOT NULL,
  `flight_number` varchar(10) NOT NULL,
  `route_id` int(10) UNSIGNED NOT NULL,
  `aircraft_id` int(10) UNSIGNED NOT NULL,
  `departure_time` datetime NOT NULL,
  `arrival_time` datetime NOT NULL,
  `status` enum('scheduled','boarding','departed','arrived','cancelled','delayed') NOT NULL DEFAULT 'scheduled',
  `economy_price` decimal(10,2) NOT NULL,
  `business_price` decimal(10,2) NOT NULL,
  `economy_seats` smallint(5) UNSIGNED NOT NULL,
  `business_seats` smallint(5) UNSIGNED NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `flights`
--

INSERT INTO `flights` (`id`, `flight_number`, `route_id`, `aircraft_id`, `departure_time`, `arrival_time`, `status`, `economy_price`, `business_price`, `economy_seats`, `business_seats`, `created_at`) VALUES
(1, 'SL101', 1, 1, '2026-06-18 06:00:00', '2026-06-18 07:20:00', 'scheduled', '4500.00', '12000.00', 144, 18, '2026-06-16 07:26:32'),
(2, 'SL102', 2, 2, '2026-06-18 09:00:00', '2026-06-18 10:20:00', 'scheduled', '4500.00', '12000.00', 144, 18, '2026-06-16 07:26:32'),
(3, 'SL201', 3, 3, '2026-06-18 08:00:00', '2026-06-18 11:40:00', 'scheduled', '9800.00', '26000.00', 144, 18, '2026-06-16 07:26:32'),
(4, 'SL202', 4, 4, '2026-06-18 14:00:00', '2026-06-18 17:40:00', 'scheduled', '9800.00', '26000.00', 144, 18, '2026-06-16 07:26:32'),
(5, 'SL301', 5, 5, '2026-06-18 07:30:00', '2026-06-18 10:00:00', 'scheduled', '7200.00', '19000.00', 80, 18, '2026-06-16 07:26:32'),
(6, 'SL302', 6, 6, '2026-06-18 16:25:39', '2026-06-18 15:30:00', 'scheduled', '7200.00', '19000.00', 80, 18, '2026-06-16 07:26:32'),
(7, 'SL401', 7, 7, '2026-06-18 10:00:00', '2026-06-18 12:00:00', 'scheduled', '6500.00', '17500.00', 144, 18, '2026-06-16 07:26:32'),
(8, 'SL501', 9, 7, '2026-06-18 11:00:00', '2026-06-19 03:50:00', 'scheduled', '18500.00', '55000.00', 350, 36, '2026-06-16 07:26:32'),
(9, 'SL601', 11, 8, '2026-06-18 09:30:00', '2026-06-18 11:05:00', 'scheduled', '5200.00', '14000.00', 200, 20, '2026-06-16 07:26:32'),
(10, 'SL103', 1, 1, '2026-06-19 07:00:00', '2026-06-19 08:20:00', 'scheduled', '4500.00', '12000.00', 144, 18, '2026-06-16 07:26:32'),
(11, 'SL203', 3, 3, '2026-06-19 09:00:00', '2026-06-19 12:40:00', 'scheduled', '9200.00', '24500.00', 144, 18, '2026-06-16 07:26:32'),
(12, 'SL403', 7, 5, '2026-06-19 06:00:00', '2026-06-19 08:00:00', 'scheduled', '6800.00', '18000.00', 144, 18, '2026-06-16 07:26:32'),
(13, 'SL701', 15, 8, '2026-06-19 12:00:00', '2026-06-19 13:50:00', 'scheduled', '5800.00', '15500.00', 200, 20, '2026-06-16 07:26:32'),
(14, 'SL104', 1, 2, '2026-06-20 15:00:00', '2026-06-20 16:20:00', 'scheduled', '3900.00', '10500.00', 144, 18, '2026-06-16 07:26:32'),
(15, 'SL204', 3, 4, '2026-06-20 07:00:00', '2025-06-20 10:40:00', 'scheduled', '9500.00', '25000.00', 144, 18, '2026-06-16 07:26:32'),
(16, 'SL502', 9, 7, '2026-06-22 22:00:00', '2026-06-23 14:50:00', 'scheduled', '17900.00', '52000.00', 350, 36, '2026-06-16 07:26:32');

-- --------------------------------------------------------

--
-- Структура таблицы `passengers`
--
-- Создание: Июн 16 2026 г., 07:23
-- Последнее обновление: Июн 16 2026 г., 14:33
--

DROP TABLE IF EXISTS `passengers`;
CREATE TABLE `passengers` (
  `id` int(10) UNSIGNED NOT NULL,
  `first_name` varchar(80) NOT NULL,
  `last_name` varchar(80) NOT NULL,
  `email` varchar(120) NOT NULL,
  `phone` varchar(30) DEFAULT NULL,
  `passport_no` varchar(30) NOT NULL,
  `birth_date` date NOT NULL,
  `category_id` int(10) UNSIGNED DEFAULT NULL,
  `loyalty_pts` int(10) UNSIGNED NOT NULL DEFAULT '0',
  `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `passengers`
--

INSERT INTO `passengers` (`id`, `first_name`, `last_name`, `email`, `phone`, `passport_no`, `birth_date`, `category_id`, `loyalty_pts`, `created_at`) VALUES
(1, 'Артём', 'Бредихин', 'artembredihin7@gmail.com', '+79661057955', '4522 877655', '2007-06-14', 2, 0, '2026-06-16 14:22:51'),
(2, 'Дарья', 'Косякина', 'myadashka2@mail.ru', '+79165591099', '2323 555666', '2007-04-02', 6, 0, '2026-06-16 14:25:29'),
(3, 'Иван', 'Иванов', 'antail.for.game@gmail.com', '+79165533099', '3322 354678', '2000-11-11', 1, 0, '2026-06-16 14:33:43');

-- --------------------------------------------------------

--
-- Структура таблицы `passenger_categories`
--
-- Создание: Июн 16 2026 г., 07:23
-- Последнее обновление: Июн 16 2026 г., 07:26
--

DROP TABLE IF EXISTS `passenger_categories`;
CREATE TABLE `passenger_categories` (
  `id` int(10) UNSIGNED NOT NULL,
  `name` varchar(60) NOT NULL,
  `description` text,
  `discount_pct` decimal(5,2) NOT NULL DEFAULT '0.00',
  `requires_document` tinyint(1) NOT NULL DEFAULT '0'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `passenger_categories`
--

INSERT INTO `passenger_categories` (`id`, `name`, `description`, `discount_pct`, `requires_document`) VALUES
(1, 'Обычный', 'Стандартный пассажир', '0.00', 0),
(2, 'Студент', 'Студенты очной формы обучения', '15.00', 1),
(3, 'Пенсионер', 'Пенсионеры от 60 лет', '20.00', 1),
(4, 'Ребёнок', 'Дети до 12 лет', '50.00', 0),
(5, 'Младенец', 'Дети до 2 лет (без места)', '90.00', 0),
(6, 'VIP', 'Участники программы лояльности', '10.00', 0),
(7, 'Военный', 'Военнослужащие', '25.00', 1),
(8, 'Льготник', 'Инвалиды и лица с ограниченными возможностями', '30.00', 1);

-- --------------------------------------------------------

--
-- Структура таблицы `payments`
--
-- Создание: Июн 16 2026 г., 07:24
-- Последнее обновление: Июн 16 2026 г., 14:33
--

DROP TABLE IF EXISTS `payments`;
CREATE TABLE `payments` (
  `id` int(10) UNSIGNED NOT NULL,
  `booking_id` int(10) UNSIGNED NOT NULL,
  `amount` decimal(10,2) NOT NULL,
  `method` enum('card','cash','bank_transfer','wallet') NOT NULL,
  `status` enum('pending','completed','failed','refunded') NOT NULL DEFAULT 'pending',
  `transaction_id` varchar(60) DEFAULT NULL,
  `paid_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `payments`
--

INSERT INTO `payments` (`id`, `booking_id`, `amount`, `method`, `status`, `transaction_id`, `paid_at`) VALUES
(1, 1, '3375.00', 'card', 'completed', NULL, '2026-06-16 14:22:51'),
(2, 2, '14320.00', 'card', 'completed', NULL, '2026-06-16 14:25:29'),
(3, 3, '4050.00', 'card', 'completed', NULL, '2026-06-16 14:33:43');

-- --------------------------------------------------------

--
-- Структура таблицы `promo_codes`
--
-- Создание: Июн 16 2026 г., 07:24
-- Последнее обновление: Июн 16 2026 г., 14:33
--

DROP TABLE IF EXISTS `promo_codes`;
CREATE TABLE `promo_codes` (
  `id` int(10) UNSIGNED NOT NULL,
  `code` varchar(30) NOT NULL,
  `discount_pct` decimal(5,2) NOT NULL,
  `valid_from` date NOT NULL,
  `valid_to` date NOT NULL,
  `max_uses` int(10) UNSIGNED NOT NULL DEFAULT '100',
  `used_count` int(10) UNSIGNED NOT NULL DEFAULT '0',
  `is_active` tinyint(1) NOT NULL DEFAULT '1'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `promo_codes`
--

INSERT INTO `promo_codes` (`id`, `code`, `discount_pct`, `valid_from`, `valid_to`, `max_uses`, `used_count`, `is_active`) VALUES
(1, 'SUMMER2026', '10.00', '2026-01-01', '2026-12-31', 500, 3, 1),
(2, 'NEWUSER', '5.00', '2025-01-01', '2025-12-31', 9999, 0, 1),
(3, 'SKY20', '20.00', '2025-05-01', '2025-07-31', 200, 0, 1),
(4, 'WELCOME15', '15.00', '2025-01-01', '2026-01-01', 1000, 0, 1);

-- --------------------------------------------------------

--
-- Структура таблицы `routes`
--
-- Создание: Июн 16 2026 г., 07:23
-- Последнее обновление: Июн 16 2026 г., 07:26
--

DROP TABLE IF EXISTS `routes`;
CREATE TABLE `routes` (
  `id` int(10) UNSIGNED NOT NULL,
  `origin_airport_id` int(10) UNSIGNED NOT NULL,
  `dest_airport_id` int(10) UNSIGNED NOT NULL,
  `distance_km` smallint(5) UNSIGNED DEFAULT NULL,
  `base_duration_min` smallint(5) UNSIGNED DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL DEFAULT '1'
) ENGINE=InnoDB DEFAULT CHARSET=utf8;

--
-- Дамп данных таблицы `routes`
--

INSERT INTO `routes` (`id`, `origin_airport_id`, `dest_airport_id`, `distance_km`, `base_duration_min`, `is_active`) VALUES
(1, 1, 2, 635, 80, 1),
(2, 2, 1, 635, 80, 1),
(3, 1, 3, 2810, 220, 1),
(4, 3, 1, 2810, 220, 1),
(5, 1, 4, 1837, 150, 1),
(6, 4, 1, 1837, 150, 1),
(7, 1, 5, 1350, 120, 1),
(8, 5, 1, 1350, 120, 1),
(9, 1, 7, 6430, 470, 1),
(10, 7, 1, 6430, 470, 1),
(11, 1, 6, 800, 95, 1),
(12, 6, 1, 800, 95, 1),
(13, 2, 3, 2900, 225, 1),
(14, 3, 2, 2900, 225, 1),
(15, 1, 8, 1250, 110, 1),
(16, 8, 1, 1250, 110, 1);

-- --------------------------------------------------------

--
-- Дублирующая структура для представления `vw_available_seats`
-- (См. Ниже фактическое представление)
--
DROP VIEW IF EXISTS `vw_available_seats`;
CREATE TABLE `vw_available_seats` (
`flight_id` int(10) unsigned
,`flight_number` varchar(10)
,`economy_available` bigint(21) unsigned
,`business_available` bigint(21) unsigned
);

-- --------------------------------------------------------

--
-- Дублирующая структура для представления `vw_bookings_full`
-- (См. Ниже фактическое представление)
--
DROP VIEW IF EXISTS `vw_bookings_full`;
CREATE TABLE `vw_bookings_full` (
`id` int(10) unsigned
,`booking_ref` varchar(10)
,`seat_class` enum('economy','business')
,`seat_number` varchar(5)
,`base_price` decimal(10,2)
,`discount_pct` decimal(5,2)
,`final_price` decimal(10,2)
,`booking_status` enum('pending','confirmed','checked_in','cancelled','refunded')
,`booked_at` timestamp
,`first_name` varchar(80)
,`last_name` varchar(80)
,`email` varchar(120)
,`passport_no` varchar(30)
,`category_name` varchar(60)
,`category_discount` decimal(5,2)
,`flight_number` varchar(10)
,`departure_time` datetime
,`arrival_time` datetime
,`origin_city` varchar(100)
,`origin_iata` char(3)
,`dest_city` varchar(100)
,`dest_iata` char(3)
,`payment_status` enum('pending','completed','failed','refunded')
,`payment_method` enum('card','cash','bank_transfer','wallet')
);

-- --------------------------------------------------------

--
-- Дублирующая структура для представления `vw_flights_full`
-- (См. Ниже фактическое представление)
--
DROP VIEW IF EXISTS `vw_flights_full`;
CREATE TABLE `vw_flights_full` (
`id` int(10) unsigned
,`flight_number` varchar(10)
,`departure_time` datetime
,`arrival_time` datetime
,`status` enum('scheduled','boarding','departed','arrived','cancelled','delayed')
,`economy_price` decimal(10,2)
,`business_price` decimal(10,2)
,`economy_seats` smallint(5) unsigned
,`business_seats` smallint(5) unsigned
,`origin_iata` char(3)
,`origin_city` varchar(100)
,`origin_country` varchar(100)
,`dest_iata` char(3)
,`dest_city` varchar(100)
,`dest_country` varchar(100)
,`distance_km` smallint(5) unsigned
,`base_duration_min` smallint(5) unsigned
,`aircraft_model` varchar(80)
,`registration` varchar(20)
);

-- --------------------------------------------------------

--
-- Структура для представления `vw_available_seats`
--
DROP TABLE IF EXISTS `vw_available_seats`;

CREATE ALGORITHM=UNDEFINED DEFINER=`j91655jq_mas`@`localhost` SQL SECURITY DEFINER VIEW `vw_available_seats`  AS SELECT `f`.`id` AS `flight_id`, `f`.`flight_number` AS `flight_number`, (`f`.`economy_seats` - count((case when ((`b`.`seat_class` = 'economy') and (`b`.`status` not in ('cancelled','refunded'))) then 1 end))) AS `economy_available`, (`f`.`business_seats` - count((case when ((`b`.`seat_class` = 'business') and (`b`.`status` not in ('cancelled','refunded'))) then 1 end))) AS `business_available` FROM (`flights` `f` left join `bookings` `b` on((`b`.`flight_id` = `f`.`id`))) GROUP BY `f`.`id`, `f`.`flight_number`, `f`.`economy_seats`, `f`.`business_seats``business_seats` ;

-- --------------------------------------------------------

--
-- Структура для представления `vw_bookings_full`
--
DROP TABLE IF EXISTS `vw_bookings_full`;

CREATE ALGORITHM=UNDEFINED DEFINER=`j91655jq_mas`@`localhost` SQL SECURITY DEFINER VIEW `vw_bookings_full`  AS SELECT `bk`.`id` AS `id`, `bk`.`booking_ref` AS `booking_ref`, `bk`.`seat_class` AS `seat_class`, `bk`.`seat_number` AS `seat_number`, `bk`.`base_price` AS `base_price`, `bk`.`discount_pct` AS `discount_pct`, `bk`.`final_price` AS `final_price`, `bk`.`status` AS `booking_status`, `bk`.`booked_at` AS `booked_at`, `p`.`first_name` AS `first_name`, `p`.`last_name` AS `last_name`, `p`.`email` AS `email`, `p`.`passport_no` AS `passport_no`, `pc`.`name` AS `category_name`, `pc`.`discount_pct` AS `category_discount`, `f`.`flight_number` AS `flight_number`, `f`.`departure_time` AS `departure_time`, `f`.`arrival_time` AS `arrival_time`, `oc`.`name` AS `origin_city`, `oa`.`iata_code` AS `origin_iata`, `dc`.`name` AS `dest_city`, `da`.`iata_code` AS `dest_iata`, `py`.`status` AS `payment_status`, `py`.`method` AS `payment_method` FROM (((((((((`bookings` `bk` join `passengers` `p` on((`p`.`id` = `bk`.`passenger_id`))) left join `passenger_categories` `pc` on((`pc`.`id` = `p`.`category_id`))) join `flights` `f` on((`f`.`id` = `bk`.`flight_id`))) join `routes` `r` on((`r`.`id` = `f`.`route_id`))) join `airports` `oa` on((`oa`.`id` = `r`.`origin_airport_id`))) join `cities` `oc` on((`oc`.`id` = `oa`.`city_id`))) join `airports` `da` on((`da`.`id` = `r`.`dest_airport_id`))) join `cities` `dc` on((`dc`.`id` = `da`.`city_id`))) left join `payments` `py` on((`py`.`booking_id` = `bk`.`id`)))) ;

-- --------------------------------------------------------

--
-- Структура для представления `vw_flights_full`
--
DROP TABLE IF EXISTS `vw_flights_full`;

CREATE ALGORITHM=UNDEFINED DEFINER=`j91655jq_mas`@`localhost` SQL SECURITY DEFINER VIEW `vw_flights_full`  AS SELECT `f`.`id` AS `id`, `f`.`flight_number` AS `flight_number`, `f`.`departure_time` AS `departure_time`, `f`.`arrival_time` AS `arrival_time`, `f`.`status` AS `status`, `f`.`economy_price` AS `economy_price`, `f`.`business_price` AS `business_price`, `f`.`economy_seats` AS `economy_seats`, `f`.`business_seats` AS `business_seats`, `oa`.`iata_code` AS `origin_iata`, `oc`.`name` AS `origin_city`, `oc`.`country` AS `origin_country`, `da`.`iata_code` AS `dest_iata`, `dc`.`name` AS `dest_city`, `dc`.`country` AS `dest_country`, `r`.`distance_km` AS `distance_km`, `r`.`base_duration_min` AS `base_duration_min`, `at2`.`model` AS `aircraft_model`, `ac`.`registration` AS `registration` FROM (((((((`flights` `f` join `routes` `r` on((`r`.`id` = `f`.`route_id`))) join `airports` `oa` on((`oa`.`id` = `r`.`origin_airport_id`))) join `cities` `oc` on((`oc`.`id` = `oa`.`city_id`))) join `airports` `da` on((`da`.`id` = `r`.`dest_airport_id`))) join `cities` `dc` on((`dc`.`id` = `da`.`city_id`))) join `aircraft` `ac` on((`ac`.`id` = `f`.`aircraft_id`))) join `aircraft_types` `at2` on((`at2`.`id` = `ac`.`aircraft_type_id`)))) ;

--
-- Индексы сохранённых таблиц
--

--
-- Индексы таблицы `aircraft`
--
ALTER TABLE `aircraft`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `registration` (`registration`),
  ADD KEY `aircraft_type_id` (`aircraft_type_id`);

--
-- Индексы таблицы `aircraft_types`
--
ALTER TABLE `aircraft_types`
  ADD PRIMARY KEY (`id`);

--
-- Индексы таблицы `airports`
--
ALTER TABLE `airports`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `iata_code` (`iata_code`),
  ADD KEY `city_id` (`city_id`);

--
-- Индексы таблицы `baggage`
--
ALTER TABLE `baggage`
  ADD PRIMARY KEY (`id`),
  ADD KEY `booking_id` (`booking_id`);

--
-- Индексы таблицы `bookings`
--
ALTER TABLE `bookings`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `booking_ref` (`booking_ref`),
  ADD KEY `passenger_id` (`passenger_id`),
  ADD KEY `promo_code_id` (`promo_code_id`),
  ADD KEY `idx_booking_ref` (`booking_ref`),
  ADD KEY `idx_booking_flight` (`flight_id`);

--
-- Индексы таблицы `cities`
--
ALTER TABLE `cities`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `iata_code` (`iata_code`);

--
-- Индексы таблицы `flights`
--
ALTER TABLE `flights`
  ADD PRIMARY KEY (`id`),
  ADD KEY `route_id` (`route_id`),
  ADD KEY `aircraft_id` (`aircraft_id`),
  ADD KEY `idx_departure` (`departure_time`),
  ADD KEY `idx_flight_num` (`flight_number`);

--
-- Индексы таблицы `passengers`
--
ALTER TABLE `passengers`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `email` (`email`),
  ADD KEY `category_id` (`category_id`),
  ADD KEY `idx_email` (`email`);

--
-- Индексы таблицы `passenger_categories`
--
ALTER TABLE `passenger_categories`
  ADD PRIMARY KEY (`id`);

--
-- Индексы таблицы `payments`
--
ALTER TABLE `payments`
  ADD PRIMARY KEY (`id`),
  ADD KEY `booking_id` (`booking_id`);

--
-- Индексы таблицы `promo_codes`
--
ALTER TABLE `promo_codes`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `code` (`code`);

--
-- Индексы таблицы `routes`
--
ALTER TABLE `routes`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `uq_route` (`origin_airport_id`,`dest_airport_id`),
  ADD KEY `dest_airport_id` (`dest_airport_id`);

--
-- AUTO_INCREMENT для сохранённых таблиц
--

--
-- AUTO_INCREMENT для таблицы `aircraft`
--
ALTER TABLE `aircraft`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT для таблицы `aircraft_types`
--
ALTER TABLE `aircraft_types`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=6;

--
-- AUTO_INCREMENT для таблицы `airports`
--
ALTER TABLE `airports`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT для таблицы `baggage`
--
ALTER TABLE `baggage`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT для таблицы `bookings`
--
ALTER TABLE `bookings`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT для таблицы `cities`
--
ALTER TABLE `cities`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=25;

--
-- AUTO_INCREMENT для таблицы `flights`
--
ALTER TABLE `flights`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=17;

--
-- AUTO_INCREMENT для таблицы `passengers`
--
ALTER TABLE `passengers`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT для таблицы `passenger_categories`
--
ALTER TABLE `passenger_categories`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=9;

--
-- AUTO_INCREMENT для таблицы `payments`
--
ALTER TABLE `payments`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT для таблицы `promo_codes`
--
ALTER TABLE `promo_codes`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=5;

--
-- AUTO_INCREMENT для таблицы `routes`
--
ALTER TABLE `routes`
  MODIFY `id` int(10) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=17;

--
-- Ограничения внешнего ключа сохраненных таблиц
--

--
-- Ограничения внешнего ключа таблицы `aircraft`
--
ALTER TABLE `aircraft`
  ADD CONSTRAINT `aircraft_ibfk_1` FOREIGN KEY (`aircraft_type_id`) REFERENCES `aircraft_types` (`id`) ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `airports`
--
ALTER TABLE `airports`
  ADD CONSTRAINT `airports_ibfk_1` FOREIGN KEY (`city_id`) REFERENCES `cities` (`id`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `baggage`
--
ALTER TABLE `baggage`
  ADD CONSTRAINT `baggage_ibfk_1` FOREIGN KEY (`booking_id`) REFERENCES `bookings` (`id`) ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `bookings`
--
ALTER TABLE `bookings`
  ADD CONSTRAINT `bookings_ibfk_1` FOREIGN KEY (`passenger_id`) REFERENCES `passengers` (`id`) ON UPDATE CASCADE,
  ADD CONSTRAINT `bookings_ibfk_2` FOREIGN KEY (`flight_id`) REFERENCES `flights` (`id`) ON UPDATE CASCADE,
  ADD CONSTRAINT `bookings_ibfk_3` FOREIGN KEY (`promo_code_id`) REFERENCES `promo_codes` (`id`) ON DELETE SET NULL;

--
-- Ограничения внешнего ключа таблицы `flights`
--
ALTER TABLE `flights`
  ADD CONSTRAINT `flights_ibfk_1` FOREIGN KEY (`route_id`) REFERENCES `routes` (`id`) ON UPDATE CASCADE,
  ADD CONSTRAINT `flights_ibfk_2` FOREIGN KEY (`aircraft_id`) REFERENCES `aircraft` (`id`) ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `passengers`
--
ALTER TABLE `passengers`
  ADD CONSTRAINT `passengers_ibfk_1` FOREIGN KEY (`category_id`) REFERENCES `passenger_categories` (`id`) ON DELETE SET NULL ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `payments`
--
ALTER TABLE `payments`
  ADD CONSTRAINT `payments_ibfk_1` FOREIGN KEY (`booking_id`) REFERENCES `bookings` (`id`) ON UPDATE CASCADE;

--
-- Ограничения внешнего ключа таблицы `routes`
--
ALTER TABLE `routes`
  ADD CONSTRAINT `routes_ibfk_1` FOREIGN KEY (`origin_airport_id`) REFERENCES `airports` (`id`) ON UPDATE CASCADE,
  ADD CONSTRAINT `routes_ibfk_2` FOREIGN KEY (`dest_airport_id`) REFERENCES `airports` (`id`) ON UPDATE CASCADE;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
