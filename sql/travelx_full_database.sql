-- =====================================================================
-- TravelX - Integrated Travel and Reservation Management System
-- COMP 207 Database Systems - Faculty of Science, Ain Shams University
-- December 2026
--
-- Project members: Ahmed Walid Mohamed; David Tarek Rizk Khalil;
--   Andrew Esmat Zaki Abdelmalek; Anton Hany Rady; Anas Ibrahim Gamil;
--   Youssef Mostafa Abdelrahim Abdallah; Johnny Samir Attia
-- Supervisor: Dr. Rania
--
-- FILE: travelx_full_database.sql
-- WHAT IT DOES: creates the travelx database (23 tables), loads the sample
--   data (548 rows) and creates the three external-schema views. This is the
--   only script needed to get a working database; the 46 queries live in
--   travelx_queries.sql because the submission asks for a separate file.
-- HOW TO RUN (MySQL 8.0.16 or later - CHECK constraints are only enforced
-- from that version; run SELECT VERSION(); if you are not sure):
--   MySQL Workbench : File > Open SQL Script > travelx_full_database.sql > Execute
--   Command line    : mysql -u root -p < travelx_full_database.sql
-- ORDER: Part 1 creates the tables (parents first), Part 2 inserts the rows
--   (parents first, so no foreign key can fail), Part 3 creates the views.
--
-- NO TRIGGERS. The team decided against triggers (decision D-55), so this
-- script creates none. What protects the rules that a constraint cannot:
--   - the seat      : UNIQUE (scheduled_flight_id, seat_number) - BR-11
--   - the room      : check query Q37 (overlapping confirmed stays)
--   - the car       : check query Q44 (overlapping confirmed rentals)
--   - refunds, seat clearing after a cancellation, documents that belong to
--     the wrong rule: check queries Q38, Q46, Q45.
-- A cancelled item keeps its row; the application sets status = 'Cancelled',
-- clears the seat and ticket of a flight item, and inserts the refund.
-- =====================================================================

-- Project members: Ahmed Walid Mohamed; David Tarek Rizk Khalil; Andrew Esmat Zaki Abdelmalek; Anton Hany Rady; Anas Ibrahim Gamil; Youssef Mostafa Abdelrahim Abdallah; Johnny Samir Attia
-- Faculty of Science, Ain Shams University - COMP 207 Database Systems, December 2026
-- =====================================================================
-- TravelX - Integrated Travel and Reservation Management System
-- PART 1: DATABASE AND TABLES (23 tables, 3NF)
-- Requires MySQL 8.0.16 or later (CHECK constraints are enforced).
--
-- Naming: entity names of the design documents are written in snake_case
--   Country -> country, VisaRequirement -> visa_requirement, ...
-- Specialisation (method 8A): booking_item is the superclass,
--   flight_item / hotel_item / car_item are the subclasses; each subclass
--   uses the superclass key as PRIMARY KEY and FOREIGN KEY.
-- No triggers in this project (team decision D-55): room and car overlap is
--   detected by the check queries Q37 and Q44, the seat is protected by UNIQUE.
-- =====================================================================

DROP DATABASE IF EXISTS travelx;
CREATE DATABASE travelx;
USE travelx;

-- ---------------------------------------------------------------------
-- 1. country (reference table: nationality, destination, issuing country)
-- ---------------------------------------------------------------------
CREATE TABLE country (
    country_id    INT PRIMARY KEY,
    country_name  VARCHAR(100) NOT NULL,
    iso_code      CHAR(3) NULL,
    UNIQUE (country_name),
    UNIQUE (iso_code)
);

-- ---------------------------------------------------------------------
-- 2. customer (a person who books and/or travels).
--    email is UNIQUE but may be NULL (companions without an email) - D-40.
--    Nationality is NOT stored here: it comes from the passport.
-- ---------------------------------------------------------------------
CREATE TABLE customer (
    customer_id    INT PRIMARY KEY,
    first_name     VARCHAR(50)  NOT NULL,
    last_name      VARCHAR(50)  NOT NULL,
    email          VARCHAR(100) NULL,
    phone          VARCHAR(20)  NULL,
    date_of_birth  DATE         NULL,
    UNIQUE (email)
);

-- ---------------------------------------------------------------------
-- 3. airline
-- ---------------------------------------------------------------------
CREATE TABLE airline (
    airline_id    INT PRIMARY KEY,
    airline_name  VARCHAR(100) NOT NULL,
    UNIQUE (airline_name)
);

-- ---------------------------------------------------------------------
-- 4. city (country is derived from the city, never stored on airport/hotel/car - D-30)
-- ---------------------------------------------------------------------
CREATE TABLE city (
    city_id     INT PRIMARY KEY,
    country_id  INT          NOT NULL,
    city_name   VARCHAR(100) NOT NULL,
    FOREIGN KEY (country_id)
        REFERENCES country (country_id),
    UNIQUE (country_id, city_name)
);

-- ---------------------------------------------------------------------
-- 5. passport (a physical passport book, independent of customer - D-06)
-- ---------------------------------------------------------------------
CREATE TABLE passport (
    passport_id         INT PRIMARY KEY,
    customer_id         INT         NOT NULL,
    issuing_country_id  INT         NOT NULL,
    passport_number     VARCHAR(20) NOT NULL,
    issue_date          DATE        NOT NULL,
    expiry_date         DATE        NOT NULL,
    FOREIGN KEY (customer_id)
        REFERENCES customer (customer_id),
    FOREIGN KEY (issuing_country_id)
        REFERENCES country (country_id),
    UNIQUE (issuing_country_id, passport_number),   -- BR-02
    CHECK (expiry_date > issue_date)
);

-- ---------------------------------------------------------------------
-- 6. visa_requirement (rule: nationality -> destination).
--    Associative entity of the recursive M:N relationship on country.
-- ---------------------------------------------------------------------
CREATE TABLE visa_requirement (
    requirement_id          INT PRIMARY KEY,
    nationality_country_id  INT NOT NULL,
    destination_country_id  INT NOT NULL,
    is_required             BOOLEAN NOT NULL,
    visa_type               VARCHAR(50) NULL,
    FOREIGN KEY (nationality_country_id)
        REFERENCES country (country_id),
    FOREIGN KEY (destination_country_id)
        REFERENCES country (country_id),
    UNIQUE (nationality_country_id, destination_country_id),  -- BR-05
    CHECK (nationality_country_id <> destination_country_id),
    CHECK ((is_required = TRUE  AND visa_type IS NOT NULL)
                               OR (is_required = FALSE AND visa_type IS NULL))
);

-- ---------------------------------------------------------------------
-- 7. required_document (documents needed for one visa rule - D-19)
-- ---------------------------------------------------------------------
CREATE TABLE required_document (
    required_document_id  INT PRIMARY KEY,
    requirement_id        INT          NOT NULL,
    document_name         VARCHAR(100) NOT NULL,
    FOREIGN KEY (requirement_id)
        REFERENCES visa_requirement (requirement_id),
    UNIQUE (requirement_id, document_name)
);

-- ---------------------------------------------------------------------
-- 8. visa_application (one attempt, one passport, one destination).
--    There is NO foreign key to visa_requirement (D-42): the rule is found
--    through (passport.issuing_country_id, destination_country_id).
-- ---------------------------------------------------------------------
CREATE TABLE visa_application (
    application_id          INT PRIMARY KEY,
    passport_id             INT  NOT NULL,
    destination_country_id  INT  NOT NULL,
    application_date        DATE NOT NULL,
    status                  VARCHAR(20) NOT NULL DEFAULT 'Draft',
    CONSTRAINT chk_visa_application_status CHECK (status IN ('Draft','Submitted','Under Review','Missing Documents', 'Approved','Rejected')),
    visa_expiry_date        DATE NULL,
    FOREIGN KEY (passport_id)
        REFERENCES passport (passport_id),
    FOREIGN KEY (destination_country_id)
        REFERENCES country (country_id),
    CHECK ((status = 'Approved' AND visa_expiry_date IS NOT NULL)
                                        OR (status <> 'Approved' AND visa_expiry_date IS NULL))
);

-- ---------------------------------------------------------------------
-- 9. submitted_document (weak / associative: application x required document)
-- ---------------------------------------------------------------------
CREATE TABLE submitted_document (
    application_id        INT  NOT NULL,
    required_document_id  INT  NOT NULL,
    submission_date       DATE NOT NULL,
    PRIMARY KEY (application_id, required_document_id),
    FOREIGN KEY (application_id)
        REFERENCES visa_application (application_id) ON DELETE CASCADE,
    FOREIGN KEY (required_document_id)
        REFERENCES required_document (required_document_id)
);

-- ---------------------------------------------------------------------
-- 10-13. Flights
-- ---------------------------------------------------------------------
CREATE TABLE airport (
    airport_id    INT PRIMARY KEY,
    iata_code     CHAR(3)      NOT NULL,
    airport_name  VARCHAR(150) NOT NULL,
    city_id       INT          NOT NULL,
    FOREIGN KEY (city_id) REFERENCES city (city_id),
    UNIQUE (iata_code)
);

-- flight = the fixed route (flight number between two airports), no date.
CREATE TABLE flight (
    flight_id             INT PRIMARY KEY,
    flight_number         VARCHAR(10) NOT NULL,
    airline_id            INT NOT NULL,
    departure_airport_id  INT NOT NULL,
    arrival_airport_id    INT NOT NULL,
    FOREIGN KEY (airline_id) REFERENCES airline (airline_id),
    FOREIGN KEY (departure_airport_id) REFERENCES airport (airport_id),
    FOREIGN KEY (arrival_airport_id)   REFERENCES airport (airport_id),
    UNIQUE (flight_number),
    CHECK (departure_airport_id <> arrival_airport_id)   -- BR-10
);

-- scheduled_flight = the route on a date and time, with capacity, price, status.
CREATE TABLE scheduled_flight (
    scheduled_flight_id  INT PRIMARY KEY,
    flight_id            INT NOT NULL,
    departure_datetime   TIMESTAMP NOT NULL,
    arrival_datetime     TIMESTAMP NOT NULL,
    capacity             INT NOT NULL,
    price                DECIMAL(10,2) NOT NULL,
    status               VARCHAR(20) NOT NULL DEFAULT 'Scheduled',
    FOREIGN KEY (flight_id) REFERENCES flight (flight_id),
    UNIQUE (flight_id, departure_datetime),
    CHECK (status IN ('Scheduled','Delayed','Cancelled','Completed')),
    CHECK (arrival_datetime > departure_datetime),             -- BR-10
    CHECK (capacity > 0),
    CHECK (price > 0)
);

-- ---------------------------------------------------------------------
-- 14-16. Hotels and cars
-- ---------------------------------------------------------------------
CREATE TABLE hotel (
    hotel_id    INT PRIMARY KEY,
    hotel_name  VARCHAR(150) NOT NULL,
    city_id     INT          NOT NULL,
    address     VARCHAR(255) NULL,
    FOREIGN KEY (city_id) REFERENCES city (city_id),
    UNIQUE (hotel_name, city_id)
);

CREATE TABLE room_type (
    room_type_id     INT PRIMARY KEY,
    hotel_id         INT           NOT NULL,
    type_name        VARCHAR(50)   NOT NULL,
    price_per_night  DECIMAL(10,2) NOT NULL,
    capacity         INT           NOT NULL,
    FOREIGN KEY (hotel_id) REFERENCES hotel (hotel_id),
    UNIQUE (hotel_id, type_name),
    -- D-48: the composite foreign key of room points at this candidate key.
    UNIQUE (hotel_id, room_type_id),
    CHECK (price_per_night > 0),
    CHECK (capacity > 0)
);

-- D-48: room carries hotel_id so that a room number is unique inside the whole
-- hotel (uq_room), and the composite foreign key keeps the room in the hotel of
-- its type. Consequence: room is 3NF but NOT BCNF (room_type_id -> hotel_id).
CREATE TABLE room (
    room_id       INT PRIMARY KEY,
    hotel_id      INT         NOT NULL,
    room_type_id  INT         NOT NULL,
    room_number   VARCHAR(10) NOT NULL,
    FOREIGN KEY (hotel_id, room_type_id)
        REFERENCES room_type (hotel_id, room_type_id),
    UNIQUE (hotel_id, room_number)
);

CREATE TABLE car (
    car_id        INT PRIMARY KEY,
    plate_number  VARCHAR(15)   NOT NULL,
    model_name    VARCHAR(80)   NOT NULL,
    category      VARCHAR(20) NOT NULL,
    daily_price   DECIMAL(10,2) NOT NULL,
    city_id       INT           NOT NULL,
    FOREIGN KEY (city_id) REFERENCES city (city_id),
    UNIQUE (plate_number),
    CHECK (category IN ('Economy','Compact','SUV','Luxury','Van')),
    CHECK (daily_price > 0)
);

-- ---------------------------------------------------------------------
-- 17-21. Booking, booking items (superclass) and the three subclasses
--   booking status and total are NOT stored: derived from items and payments (D-32).
-- ---------------------------------------------------------------------
CREATE TABLE booking (
    booking_id    INT PRIMARY KEY,
    customer_id   INT      NOT NULL,                      -- the booker
    booking_date  TIMESTAMP NOT NULL,
    FOREIGN KEY (customer_id) REFERENCES customer (customer_id)
);

CREATE TABLE booking_item (
    booking_item_id  INT PRIMARY KEY,
    booking_id       INT NOT NULL,
    traveler_id      INT NOT NULL,                        -- the person who travels (D-33)
    service_type     VARCHAR(20) NOT NULL,   -- defining attribute
    price            DECIMAL(10,2) NOT NULL,              -- frozen at booking time (BR-19)
    status           VARCHAR(20) NOT NULL DEFAULT 'Confirmed',
    FOREIGN KEY (booking_id)  REFERENCES booking (booking_id),
    FOREIGN KEY (traveler_id) REFERENCES customer (customer_id),
    CHECK (service_type IN ('Flight','Hotel','Car')),
    CHECK (status IN ('Confirmed','Cancelled')),
    CHECK (price >= 0)
);

CREATE TABLE flight_item (
    booking_item_id      INT PRIMARY KEY,
    scheduled_flight_id  INT         NOT NULL,
    seat_number          VARCHAR(5)  NULL,                -- emptied on cancellation (D-23, D-44)
    ticket_number        VARCHAR(20) NULL,
    FOREIGN KEY (booking_item_id)
        REFERENCES booking_item (booking_item_id) ON DELETE CASCADE,
    FOREIGN KEY (scheduled_flight_id)
        REFERENCES scheduled_flight (scheduled_flight_id),
    UNIQUE (scheduled_flight_id, seat_number),   -- BR-11 (NULLs allowed)
    UNIQUE (ticket_number)
);

CREATE TABLE hotel_item (
    booking_item_id  INT PRIMARY KEY,
    room_id          INT  NOT NULL,
    check_in_date    DATE NOT NULL,
    check_out_date   DATE NOT NULL,
    guest_count      INT  NOT NULL,
    FOREIGN KEY (booking_item_id)
        REFERENCES booking_item (booking_item_id) ON DELETE CASCADE,
    FOREIGN KEY (room_id) REFERENCES room (room_id),
    CHECK (check_out_date > check_in_date),
    CHECK (guest_count > 0)
);

CREATE TABLE car_item (
    booking_item_id  INT PRIMARY KEY,
    car_id           INT  NOT NULL,
    pickup_date      DATE NOT NULL,
    return_date      DATE NOT NULL,
    FOREIGN KEY (booking_item_id)
        REFERENCES booking_item (booking_item_id) ON DELETE CASCADE,
    FOREIGN KEY (car_id) REFERENCES car (car_id),
    CHECK (return_date > pickup_date)
);

-- ---------------------------------------------------------------------
-- 22-23. payment (on the booking) and refund (on one cancelled item)
-- ---------------------------------------------------------------------
CREATE TABLE payment (
    payment_id    INT PRIMARY KEY,
    booking_id    INT           NOT NULL,
    amount        DECIMAL(10,2) NOT NULL,
    payment_date  TIMESTAMP      NOT NULL,
    method        VARCHAR(20) NOT NULL,
    status        VARCHAR(20) NOT NULL,
    FOREIGN KEY (booking_id) REFERENCES booking (booking_id),
    CHECK (method IN ('Cash','Credit Card','Bank Transfer','Mobile Wallet')),
    CHECK (status IN ('Completed','Pending','Failed')),
    CHECK (amount > 0)                                  -- BR-21
);

CREATE TABLE refund (
    refund_id        INT PRIMARY KEY,
    booking_item_id  INT           NOT NULL,
    amount           DECIMAL(10,2) NOT NULL,
    refund_date      TIMESTAMP      NOT NULL,
    reason           VARCHAR(255)  NOT NULL,
    FOREIGN KEY (booking_item_id) REFERENCES booking_item (booking_item_id),
    UNIQUE (booking_item_id),                               -- D-36
    CHECK (amount > 0)
);

-- =====================================================================
-- PART 2: SAMPLE DATA (548 rows in 23 tables)
--   Realistic, reproducible rows: every question in travelx_queries.sql returns a
--   meaningful result on this data, and every check query returns 0 rows.
--   Rows are inserted parent first, so no foreign key can fail.
-- =====================================================================
USE travelx;

-- 13 rows: Reference data: countries
INSERT INTO country (country_id, country_name, iso_code) VALUES
  (1, 'Egypt', 'EGY'),
  (2, 'Saudi Arabia', 'SAU'),
  (3, 'United Arab Emirates', 'ARE'),
  (4, 'Turkey', 'TUR'),
  (5, 'United Kingdom', 'GBR'),
  (6, 'France', 'FRA'),
  (7, 'Germany', 'DEU'),
  (8, 'Italy', 'ITA'),
  (9, 'Spain', 'ESP'),
  (10, 'United States', 'USA'),
  (11, 'Japan', 'JPN'),
  (12, 'Greece', 'GRC'),
  (13, 'Thailand', 'THA');

-- 20 rows: Customers (bookers and travellers)
INSERT INTO customer (customer_id, first_name, last_name, email, phone, date_of_birth) VALUES
  (1, 'Aya', 'Kamel', 'aya.kamel@mail.com', '+20 100 214 5561', '1994-03-12'),
  (2, 'Nada', 'Soliman', 'nada.soliman@mail.com', '+20 101 887 3320', '1997-07-25'),
  (3, 'Youssef', 'Saleh', 'youssef.saleh@mail.com', '+20 102 554 7714', '1990-11-04'),
  (4, 'Mariam', 'Adel', 'mariam.adel@mail.com', '+20 106 330 9982', '1999-01-18'),
  (5, 'Omar', 'Fathy', 'omar.fathy@mail.com', '+20 100 771 2245', '1988-05-30'),
  (6, 'Salma', 'Nabil', NULL, '+20 109 442 6613', '2005-09-08'),
  (7, 'Karim', 'Hassan', 'karim.hassan@mail.com', '+20 101 220 4478', '1992-02-14'),
  (8, 'Hana', 'Mostafa', 'hana.mostafa@mail.com', '+20 106 998 1120', '1996-06-21'),
  (9, 'Tarek', 'Ibrahim', 'tarek.ibrahim@mail.com', '+20 102 771 8834', '1985-12-02'),
  (10, 'Farida', 'Amin', 'farida.amin@mail.com', '+20 100 553 6602', '2000-08-17'),
  (11, 'Ahmed', 'Waleed', 'ahmed.waleed@mail.com', '+20 103 318 8721', '2007-06-18'),
  (12, 'Laila', 'Samir', 'laila.samir@mail.com', '+20 101 664 2290', '1993-10-09'),
  (13, 'Mohamed', 'Reda', 'mohamed.reda@mail.com', '+20 106 220 5517', '1991-04-27'),
  (14, 'Nourhan', 'Eid', NULL, '+20 109 771 3345', '2004-03-05'),
  (15, 'David', 'Tarek', 'david.tarek@mail.com', '+20 100 887 4412', '2003-11-23'),
  (16, 'Andrew', 'Esmat', 'andrew.esmat@mail.com', '+20 102 330 7790', '2002-07-11'),
  (17, 'Anton', 'Hany', 'anton.hany@mail.com', '+20 106 554 1203', '2003-01-30'),
  (18, 'Anas', 'Ibrahim', 'anas.ibrahim@mail.com', '+20 101 220 8867', '2002-09-16'),
  (19, 'Johnny', 'Samir', 'johnny.samir@mail.com', '+20 109 118 6620', '2001-12-07'),
  (20, 'Youssef', 'Mostafa', 'youssef.mostafa@mail.com', '+20 100 442 9931', '2002-05-19');

-- 7 rows: Airlines
INSERT INTO airline (airline_id, airline_name) VALUES
  (1, 'EgyptAir'),
  (2, 'Emirates'),
  (3, 'Saudia'),
  (4, 'Turkish Airlines'),
  (5, 'British Airways'),
  (6, 'Air France'),
  (7, 'Lufthansa');

-- 18 rows: Cities
INSERT INTO city (city_id, country_id, city_name) VALUES
  (1, 1, 'Cairo'),
  (2, 1, 'Alexandria'),
  (3, 1, 'Sharm El-Sheikh'),
  (4, 3, 'Dubai'),
  (5, 3, 'Abu Dhabi'),
  (6, 2, 'Riyadh'),
  (7, 2, 'Jeddah'),
  (8, 4, 'Istanbul'),
  (9, 4, 'Antalya'),
  (10, 5, 'London'),
  (11, 6, 'Paris'),
  (12, 7, 'Berlin'),
  (13, 8, 'Rome'),
  (14, 9, 'Madrid'),
  (15, 10, 'New York'),
  (16, 11, 'Tokyo'),
  (17, 12, 'Athens'),
  (18, 13, 'Bangkok');

-- 23 rows: Passports
INSERT INTO passport (passport_id, customer_id, issuing_country_id, passport_number, issue_date, expiry_date) VALUES
  (1, 1, 1, 'A20148855', '2021-03-10', '2031-03-09'),
  (2, 2, 1, 'A20993341', '2022-05-01', '2032-04-30'),
  (3, 3, 1, 'A19772460', '2019-01-15', '2027-01-14'),
  (4, 3, 1, 'A21455082', '2022-06-20', '2032-06-19'),
  (5, 14, 1, 'A19004517', '2020-11-05', '2026-11-04'),
  (6, 5, 1, 'A20336678', '2021-02-18', '2031-02-17'),
  (7, 6, 1, 'A21881294', '2022-08-30', '2032-08-29'),
  (8, 7, 1, 'A19553008', '2020-07-12', '2027-02-11'),
  (9, 7, 1, 'A22107736', '2023-01-10', '2033-01-09'),
  (10, 8, 1, 'A20774125', '2021-09-25', '2031-09-24'),
  (11, 9, 1, 'A21118663', '2022-04-14', '2032-04-13'),
  (12, 10, 1, 'A19902480', '2020-12-01', '2030-11-30'),
  (13, 11, 1, 'A20559731', '2021-03-03', '2031-03-02'),
  (14, 11, 1, 'A22346609', '2023-07-07', '2033-07-06'),
  (15, 12, 1, 'A21002397', '2022-10-19', '2032-10-18'),
  (16, 13, 1, 'A20667412', '2021-06-06', '2031-06-05'),
  (17, 4, 1, 'A19338825', '2020-02-22', '2030-02-21'),
  (18, 15, 1, 'A18889034', '2019-12-12', '2029-12-11'),
  (19, 16, 1, 'A21220958', '2021-11-11', '2031-11-10'),
  (20, 17, 1, 'A21774506', '2022-05-05', '2032-05-04'),
  (21, 18, 1, 'A20111288', '2020-09-09', '2030-09-08'),
  (22, 19, 2, 'S4490217', '2021-01-20', '2031-01-19'),
  (23, 20, 3, 'U7731905', '2022-03-15', '2032-03-14');

-- 25 rows: Visa rules per (nationality, destination)
INSERT INTO visa_requirement (requirement_id, nationality_country_id, destination_country_id, is_required, visa_type) VALUES
  (1, 1, 2, TRUE, 'Tourist'),
  (2, 1, 3, TRUE, 'Tourist'),
  (3, 1, 4, TRUE, 'e-Visa'),
  (4, 1, 5, TRUE, 'Tourist'),
  (5, 1, 6, TRUE, 'Tourist'),
  (6, 1, 7, TRUE, 'Tourist'),
  (7, 1, 8, TRUE, 'Tourist'),
  (8, 1, 9, TRUE, 'Tourist'),
  (9, 1, 10, TRUE, 'Tourist'),
  (10, 1, 11, TRUE, 'Tourist'),
  (11, 1, 12, TRUE, 'Tourist'),
  (12, 1, 13, TRUE, 'Tourist'),
  (13, 2, 1, TRUE, 'Tourist'),
  (14, 2, 3, TRUE, 'e-Visa'),
  (15, 2, 5, TRUE, 'Tourist'),
  (16, 3, 1, TRUE, 'Tourist'),
  (17, 3, 5, TRUE, 'Tourist'),
  (18, 3, 11, TRUE, 'Tourist'),
  (19, 4, 1, TRUE, 'e-Visa'),
  (20, 4, 6, TRUE, 'Tourist'),
  (21, 5, 1, TRUE, 'Tourist'),
  (22, 5, 4, TRUE, 'e-Visa'),
  (23, 5, 6, FALSE, NULL),
  (24, 5, 9, FALSE, NULL),
  (25, 3, 4, TRUE, 'Tourist');

-- 50 rows: Documents required by each visa rule
INSERT INTO required_document (required_document_id, requirement_id, document_name) VALUES
  (1, 1, 'Passport copy'),
  (2, 1, 'Personal photo'),
  (3, 1, 'Bank statement (3 months)'),
  (4, 1, 'Hotel reservation'),
  (5, 2, 'Passport copy'),
  (6, 2, 'Personal photo'),
  (7, 2, 'Flight itinerary'),
  (8, 3, 'Passport copy'),
  (9, 3, 'Personal photo'),
  (10, 3, 'Hotel reservation'),
  (11, 4, 'Passport copy'),
  (12, 4, 'Personal photo'),
  (13, 4, 'Bank statement (3 months)'),
  (14, 4, 'Employment letter'),
  (15, 5, 'Passport copy'),
  (16, 5, 'Personal photo'),
  (17, 5, 'Travel insurance'),
  (18, 6, 'Passport copy'),
  (19, 6, 'Personal photo'),
  (20, 6, 'Bank statement (3 months)'),
  (21, 7, 'Passport copy'),
  (22, 7, 'Personal photo'),
  (23, 7, 'Travel insurance'),
  (24, 8, 'Passport copy'),
  (25, 8, 'Personal photo'),
  (26, 8, 'Flight itinerary'),
  (27, 9, 'Passport copy'),
  (28, 9, 'Personal photo'),
  (29, 9, 'Bank statement (3 months)'),
  (30, 9, 'Employment letter'),
  (31, 10, 'Passport copy'),
  (32, 10, 'Personal photo'),
  (33, 10, 'Flight itinerary'),
  (34, 11, 'Passport copy'),
  (35, 11, 'Personal photo'),
  (36, 11, 'Travel insurance'),
  (37, 12, 'Passport copy'),
  (38, 12, 'Personal photo'),
  (39, 13, 'Passport copy'),
  (40, 13, 'Personal photo'),
  (41, 14, 'Passport copy'),
  (42, 14, 'Hotel reservation'),
  (43, 15, 'Passport copy'),
  (44, 15, 'Bank statement (3 months)'),
  (45, 16, 'Passport copy'),
  (46, 16, 'Personal photo'),
  (47, 19, 'Passport copy'),
  (48, 19, 'Personal photo'),
  (49, 21, 'Passport copy'),
  (50, 21, 'Travel insurance');

-- 20 rows: Visa applications
INSERT INTO visa_application (application_id, passport_id, destination_country_id, application_date, status, visa_expiry_date) VALUES
  (1, 1, 2, '2026-10-02', 'Submitted', NULL),
  (2, 2, 3, '2026-10-05', 'Missing Documents', NULL),
  (3, 3, 4, '2026-10-08', 'Missing Documents', NULL),
  (4, 6, 5, '2026-10-11', 'Submitted', NULL),
  (5, 7, 6, '2026-10-14', 'Draft', NULL),
  (6, 8, 2, '2026-10-16', 'Approved', '2026-12-05'),
  (7, 10, 10, '2026-10-18', 'Under Review', NULL),
  (8, 11, 11, '2026-10-20', 'Draft', NULL),
  (9, 12, 12, '2026-10-22', 'Missing Documents', NULL),
  (10, 13, 13, '2026-10-24', 'Submitted', NULL),
  (11, 15, 8, '2026-10-25', 'Approved', '2027-06-30'),
  (12, 16, 9, '2026-10-26', 'Rejected', NULL),
  (13, 17, 7, '2026-10-27', 'Under Review', NULL),
  (14, 18, 5, '2026-10-28', 'Approved', '2027-08-15'),
  (15, 19, 2, '2026-10-29', 'Missing Documents', NULL),
  (16, 20, 3, '2026-10-30', 'Approved', '2026-12-28'),
  (17, 22, 5, '2026-11-01', 'Under Review', NULL),
  (18, 23, 1, '2026-11-02', 'Submitted', NULL),
  (19, 21, 2, '2026-11-03', 'Draft', NULL),
  (20, 5, 3, '2026-11-04', 'Rejected', NULL);

-- 52 rows: Documents submitted with each application
INSERT INTO submitted_document (application_id, required_document_id, submission_date) VALUES
  (1, 1, '2026-10-02'),
  (1, 2, '2026-10-02'),
  (1, 3, '2026-10-02'),
  (1, 4, '2026-10-02'),
  (2, 5, '2026-10-05'),
  (2, 6, '2026-10-05'),
  (3, 8, '2026-10-08'),
  (3, 9, '2026-10-08'),
  (4, 11, '2026-10-11'),
  (4, 12, '2026-10-11'),
  (4, 13, '2026-10-11'),
  (4, 14, '2026-10-11'),
  (5, 15, '2026-10-14'),
  (5, 16, '2026-10-14'),
  (6, 1, '2026-10-16'),
  (6, 2, '2026-10-16'),
  (6, 3, '2026-10-16'),
  (6, 4, '2026-10-16'),
  (7, 27, '2026-10-18'),
  (7, 28, '2026-10-18'),
  (7, 29, '2026-10-18'),
  (7, 30, '2026-10-18'),
  (9, 34, '2026-10-22'),
  (9, 35, '2026-10-22'),
  (10, 37, '2026-10-24'),
  (10, 38, '2026-10-24'),
  (11, 21, '2026-10-25'),
  (11, 22, '2026-10-25'),
  (11, 23, '2026-10-25'),
  (12, 24, '2026-10-26'),
  (12, 25, '2026-10-26'),
  (12, 26, '2026-10-26'),
  (13, 18, '2026-10-27'),
  (13, 19, '2026-10-27'),
  (13, 20, '2026-10-27'),
  (14, 11, '2026-10-28'),
  (14, 12, '2026-10-28'),
  (14, 13, '2026-10-28'),
  (14, 14, '2026-10-28'),
  (15, 1, '2026-10-29'),
  (15, 2, '2026-10-29'),
  (15, 3, '2026-10-29'),
  (16, 5, '2026-10-30'),
  (16, 6, '2026-10-30'),
  (16, 7, '2026-10-30'),
  (17, 43, '2026-11-01'),
  (17, 44, '2026-11-01'),
  (18, 45, '2026-11-02'),
  (18, 46, '2026-11-02'),
  (19, 1, '2026-11-03'),
  (20, 5, '2026-11-04'),
  (20, 6, '2026-11-04');

-- 16 rows: Airports
INSERT INTO airport (airport_id, iata_code, airport_name, city_id) VALUES
  (1, 'CAI', 'Cairo International Airport', 1),
  (2, 'HBE', 'Borg El Arab Airport', 2),
  (3, 'SSH', 'Sharm El-Sheikh International Airport', 3),
  (4, 'DXB', 'Dubai International Airport', 4),
  (5, 'AUH', 'Zayed International Airport', 5),
  (6, 'RUH', 'King Khalid International Airport', 6),
  (7, 'JED', 'King Abdulaziz International Airport', 7),
  (8, 'IST', 'Istanbul Airport', 8),
  (9, 'AYT', 'Antalya Airport', 9),
  (10, 'LHR', 'London Heathrow Airport', 10),
  (11, 'CDG', 'Paris Charles de Gaulle Airport', 11),
  (12, 'BER', 'Berlin Brandenburg Airport', 12),
  (13, 'FCO', 'Rome Fiumicino Airport', 13),
  (14, 'MAD', 'Madrid Barajas Airport', 14),
  (15, 'JFK', 'New York John F. Kennedy Airport', 15),
  (16, 'NRT', 'Tokyo Narita Airport', 16);

-- 15 rows: Flight routes
INSERT INTO flight (flight_id, flight_number, airline_id, departure_airport_id, arrival_airport_id) VALUES
  (1, 'MS101', 1, 1, 4),
  (2, 'MS202', 1, 1, 7),
  (3, 'MS303', 1, 1, 8),
  (4, 'MS404', 1, 1, 13),
  (5, 'EK501', 2, 4, 1),
  (6, 'EK502', 2, 4, 10),
  (7, 'SV601', 3, 6, 1),
  (8, 'SV602', 3, 7, 1),
  (9, 'TK701', 4, 8, 1),
  (10, 'TK702', 4, 8, 9),
  (11, 'BA801', 5, 10, 15),
  (12, 'BA802', 5, 10, 11),
  (13, 'AF901', 6, 11, 1),
  (14, 'LH1001', 7, 14, 12),
  (15, 'LH1002', 7, 14, 13);

-- 27 rows: Scheduled flights (dated instances)
INSERT INTO scheduled_flight (scheduled_flight_id, flight_id, departure_datetime, arrival_datetime, capacity, price, status) VALUES
  (1, 1, '2026-12-05 08:00:00', '2026-12-05 11:30:00', 3, 4200.00, 'Scheduled'),
  (2, 1, '2026-12-06 08:00:00', '2026-12-06 11:30:00', 60, 4200.00, 'Scheduled'),
  (3, 2, '2026-12-05 10:15:00', '2026-12-05 12:40:00', 40, 5100.00, 'Scheduled'),
  (4, 2, '2026-12-07 10:15:00', '2026-12-07 12:40:00', 40, 5100.00, 'Scheduled'),
  (5, 3, '2026-12-05 14:00:00', '2026-12-05 17:20:00', 50, 3800.00, 'Scheduled'),
  (6, 3, '2026-12-08 14:00:00', '2026-12-08 17:20:00', 50, 3900.00, 'Scheduled'),
  (7, 4, '2026-12-05 18:30:00', '2026-12-05 22:00:00', 45, 4600.00, 'Scheduled'),
  (8, 4, '2026-11-20 18:30:00', '2026-11-20 22:00:00', 45, 4400.00, 'Completed'),
  (9, 5, '2026-12-06 09:00:00', '2026-12-06 11:15:00', 55, 6300.00, 'Scheduled'),
  (10, 5, '2026-12-09 09:00:00', '2026-12-09 11:15:00', 55, 6300.00, 'Scheduled'),
  (11, 6, '2026-12-10 13:00:00', '2026-12-10 17:30:00', 60, 9800.00, 'Scheduled'),
  (12, 7, '2026-12-06 07:30:00', '2026-12-06 09:45:00', 40, 5200.00, 'Scheduled'),
  (13, 8, '2026-12-11 16:00:00', '2026-12-11 18:10:00', 35, 4900.00, 'Scheduled'),
  (14, 9, '2026-12-07 11:00:00', '2026-12-07 14:30:00', 48, 3600.00, 'Scheduled'),
  (15, 9, '2026-12-12 11:00:00', '2026-12-12 14:30:00', 48, 3700.00, 'Delayed'),
  (16, 10, '2026-12-13 15:00:00', '2026-12-13 16:20:00', 30, 1500.00, 'Scheduled'),
  (17, 11, '2026-12-14 20:00:00', '2026-12-14 23:30:00', 70, 12500.00, 'Scheduled'),
  (18, 12, '2026-12-15 08:45:00', '2026-12-15 11:00:00', 65, 4100.00, 'Scheduled'),
  (19, 13, '2026-12-09 19:00:00', '2026-12-09 23:50:00', 58, 7200.00, 'Scheduled'),
  (20, 14, '2026-12-16 06:30:00', '2026-12-16 09:40:00', 52, 3100.00, 'Scheduled'),
  (21, 15, '2026-12-17 12:00:00', '2026-12-17 15:10:00', 52, 2900.00, 'Scheduled'),
  (22, 1, '2026-11-22 08:00:00', '2026-11-22 11:30:00', 60, 4000.00, 'Completed'),
  (23, 5, '2026-11-25 09:00:00', '2026-11-25 11:15:00', 55, 6100.00, 'Completed'),
  (24, 7, '2026-11-28 07:30:00', '2026-11-28 09:45:00', 40, 5000.00, 'Completed'),
  (25, 3, '2026-12-19 14:00:00', '2026-12-19 17:20:00', 50, 3900.00, 'Cancelled'),
  (26, 9, '2026-12-20 11:00:00', '2026-12-20 14:30:00', 48, 3750.00, 'Scheduled'),
  (27, 6, '2026-12-21 13:00:00', '2026-12-21 17:30:00', 60, 9900.00, 'Scheduled');

-- 10 rows: Hotels
INSERT INTO hotel (hotel_id, hotel_name, city_id, address) VALUES
  (1, 'Burj Al Arab Suites', 4, 'Jumeirah Street, Dubai'),
  (2, 'Marina View Hotel', 4, 'Marina Walk, Dubai'),
  (3, 'Nile Ritz Hotel', 1, 'Corniche El Nil, Cairo'),
  (4, 'Pyramids Garden Hotel', 1, 'Giza Road, Cairo'),
  (5, 'Bosphorus Palace', 8, 'Besiktas, Istanbul'),
  (6, 'Thames Court Hotel', 10, 'South Bank, London'),
  (7, 'Riviera Hotel', 11, 'Rue de Rivoli, Paris'),
  (8, 'Colosseum Inn', 13, 'Via Nazionale, Rome'),
  (9, 'Acropolis View', 17, 'Plaka, Athens'),
  (10, 'Bangkok Riverside', 18, 'Charoen Krung, Bangkok');

-- 20 rows: Room types
INSERT INTO room_type (room_type_id, hotel_id, type_name, price_per_night, capacity) VALUES
  (1, 1, 'Deluxe Room', 4500.00, 2),
  (2, 1, 'Suite', 8000.00, 4),
  (3, 2, 'Standard Room', 2800.00, 2),
  (4, 2, 'Deluxe Room', 3900.00, 3),
  (5, 3, 'Standard Room', 2200.00, 2),
  (6, 3, 'Deluxe Room', 3400.00, 3),
  (7, 4, 'Standard Room', 1900.00, 2),
  (8, 4, 'Family Room', 3100.00, 5),
  (9, 5, 'Standard Room', 2000.00, 2),
  (10, 5, 'Suite', 4200.00, 4),
  (11, 6, 'Standard Room', 5200.00, 2),
  (12, 6, 'Deluxe Room', 6800.00, 3),
  (13, 7, 'Standard Room', 4800.00, 2),
  (14, 7, 'Deluxe Room', 6100.00, 3),
  (15, 8, 'Standard Room', 3900.00, 2),
  (16, 8, 'Deluxe Room', 5200.00, 3),
  (17, 9, 'Standard Room', 2600.00, 2),
  (18, 9, 'Deluxe Room', 3500.00, 3),
  (19, 10, 'Standard Room', 1200.00, 2),
  (20, 10, 'Deluxe Room', 1800.00, 3);

-- 50 rows: Rooms
INSERT INTO room (room_id, hotel_id, room_type_id, room_number) VALUES
  (1, 1, 1, '101'),
  (2, 1, 1, '102'),
  (3, 1, 1, '103'),
  (4, 1, 2, '104'),
  (5, 1, 2, '105'),
  (6, 2, 3, '201'),
  (7, 2, 3, '202'),
  (8, 2, 3, '203'),
  (9, 2, 4, '204'),
  (10, 2, 4, '205'),
  (11, 3, 5, '301'),
  (12, 3, 5, '302'),
  (13, 3, 5, '303'),
  (14, 3, 6, '304'),
  (15, 3, 6, '305'),
  (16, 4, 7, '401'),
  (17, 4, 7, '402'),
  (18, 4, 7, '403'),
  (19, 4, 8, '404'),
  (20, 4, 8, '405'),
  (21, 5, 9, '501'),
  (22, 5, 9, '502'),
  (23, 5, 9, '503'),
  (24, 5, 10, '504'),
  (25, 5, 10, '505'),
  (26, 6, 11, '601'),
  (27, 6, 11, '602'),
  (28, 6, 11, '603'),
  (29, 6, 12, '604'),
  (30, 6, 12, '605'),
  (31, 7, 13, '701'),
  (32, 7, 13, '702'),
  (33, 7, 13, '703'),
  (34, 7, 14, '704'),
  (35, 7, 14, '705'),
  (36, 8, 15, '801'),
  (37, 8, 15, '802'),
  (38, 8, 15, '803'),
  (39, 8, 16, '804'),
  (40, 8, 16, '805'),
  (41, 9, 17, '901'),
  (42, 9, 17, '902'),
  (43, 9, 17, '903'),
  (44, 9, 18, '904'),
  (45, 9, 18, '905'),
  (46, 10, 19, '1001'),
  (47, 10, 19, '1002'),
  (48, 10, 19, '1003'),
  (49, 10, 20, '1004'),
  (50, 10, 20, '1005');

-- 14 rows: Cars
INSERT INTO car (car_id, plate_number, model_name, category, daily_price, city_id) VALUES
  (1, 'CAI-1201', 'Hyundai Elantra', 'Economy', 850.00, 1),
  (2, 'CAI-1202', 'Kia Cerato', 'Economy', 900.00, 1),
  (3, 'CAI-1203', 'Toyota Corolla', 'Compact', 1200.00, 1),
  (4, 'CAI-1204', 'Nissan X-Trail', 'SUV', 2200.00, 1),
  (5, 'DXB-4401', 'Toyota Yaris', 'Economy', 950.00, 4),
  (6, 'DXB-4402', 'Mitsubishi Pajero', 'SUV', 2400.00, 4),
  (7, 'DXB-4403', 'BMW 5 Series', 'Luxury', 4800.00, 4),
  (8, 'IST-7701', 'Renault Clio', 'Compact', 1100.00, 8),
  (9, 'IST-7702', 'Mercedes Vito', 'Van', 1800.00, 8),
  (10, 'LON-8801', 'Vauxhall Corsa', 'Compact', 1900.00, 10),
  (11, 'LON-8802', 'Range Rover Velar', 'Luxury', 5200.00, 10),
  (12, 'ROM-9901', 'Fiat Panda', 'Economy', 1000.00, 13),
  (13, 'ROM-9902', 'Volkswagen Golf', 'Compact', 1250.00, 13),
  (14, 'ATH-6601', 'Opel Corsa', 'Economy', 780.00, 17);

-- 26 rows: Bookings
INSERT INTO booking (booking_id, customer_id, booking_date) VALUES
  (1, 1, '2026-10-20 09:14:00'),
  (2, 2, '2026-10-22 18:42:00'),
  (3, 3, '2026-10-25 11:05:00'),
  (4, 4, '2026-10-27 20:31:00'),
  (5, 5, '2026-11-01 08:57:00'),
  (6, 6, '2026-11-03 13:20:00'),
  (7, 8, '2026-11-05 10:02:00'),
  (8, 8, '2026-11-06 16:45:00'),
  (9, 9, '2026-11-08 12:11:00'),
  (10, 10, '2026-11-10 07:39:00'),
  (11, 11, '2026-11-12 19:26:00'),
  (12, 12, '2026-11-13 09:48:00'),
  (13, 13, '2026-11-15 14:33:00'),
  (14, 14, '2026-11-16 21:07:00'),
  (15, 15, '2026-11-18 11:52:00'),
  (16, 16, '2026-11-20 08:15:00'),
  (17, 17, '2026-11-21 17:04:00'),
  (18, 18, '2026-11-22 10:38:00'),
  (19, 19, '2026-11-24 13:59:00'),
  (20, 20, '2026-11-05 15:22:00'),
  (21, 4, '2026-11-26 12:47:00'),
  (22, 3, '2026-11-27 09:05:00'),
  (23, 15, '2026-11-28 18:30:00'),
  (24, 12, '2026-11-10 20:14:00'),
  (25, 2, '2026-11-29 08:44:00'),
  (26, 5, '2026-11-30 16:19:00');

-- 54 rows: Booking items (superclass)
INSERT INTO booking_item (booking_item_id, booking_id, traveler_id, service_type, price, status) VALUES
  (1, 1, 1, 'Flight', 4200.00, 'Confirmed'),
  (2, 1, 1, 'Hotel', 18000.00, 'Confirmed'),
  (3, 2, 2, 'Flight', 5100.00, 'Confirmed'),
  (4, 2, 2, 'Flight', 4900.00, 'Confirmed'),
  (5, 2, 2, 'Hotel', 16800.00, 'Confirmed'),
  (6, 3, 3, 'Flight', 4200.00, 'Confirmed'),
  (7, 3, 3, 'Hotel', 19200.00, 'Cancelled'),
  (8, 3, 3, 'Car', 2850.00, 'Cancelled'),
  (9, 4, 4, 'Flight', 3800.00, 'Confirmed'),
  (10, 4, 4, 'Hotel', 32000.00, 'Confirmed'),
  (11, 4, 4, 'Car', 2850.00, 'Confirmed'),
  (12, 5, 5, 'Flight', 3900.00, 'Confirmed'),
  (13, 5, 5, 'Flight', 3700.00, 'Confirmed'),
  (14, 5, 5, 'Hotel', 8800.00, 'Confirmed'),
  (15, 6, 6, 'Hotel', 6600.00, 'Confirmed'),
  (16, 7, 7, 'Flight', 5100.00, 'Confirmed'),
  (17, 7, 7, 'Hotel', 6600.00, 'Confirmed'),
  (18, 8, 8, 'Car', 2550.00, 'Confirmed'),
  (19, 9, 9, 'Flight', 4200.00, 'Confirmed'),
  (20, 9, 9, 'Hotel', 13600.00, 'Confirmed'),
  (21, 10, 10, 'Flight', 4200.00, 'Confirmed'),
  (22, 10, 10, 'Flight', 6300.00, 'Confirmed'),
  (23, 10, 10, 'Hotel', 7600.00, 'Confirmed'),
  (24, 11, 11, 'Hotel', 7600.00, 'Confirmed'),
  (25, 11, 11, 'Car', 4400.00, 'Confirmed'),
  (26, 12, 12, 'Flight', 5100.00, 'Confirmed'),
  (27, 12, 12, 'Flight', 4900.00, 'Confirmed'),
  (28, 13, 13, 'Flight', 3800.00, 'Confirmed'),
  (29, 13, 13, 'Hotel', 8000.00, 'Confirmed'),
  (30, 14, 14, 'Hotel', 8000.00, 'Confirmed'),
  (31, 15, 15, 'Flight', 3600.00, 'Confirmed'),
  (32, 15, 15, 'Flight', 3750.00, 'Confirmed'),
  (33, 15, 15, 'Hotel', 15600.00, 'Confirmed'),
  (34, 16, 17, 'Flight', 9800.00, 'Confirmed'),
  (35, 16, 17, 'Hotel', 18000.00, 'Confirmed'),
  (36, 16, 17, 'Car', 9600.00, 'Confirmed'),
  (37, 17, 17, 'Hotel', 20800.00, 'Confirmed'),
  (38, 18, 18, 'Flight', 12500.00, 'Confirmed'),
  (39, 18, 18, 'Flight', 4100.00, 'Confirmed'),
  (40, 19, 19, 'Flight', 4400.00, 'Confirmed'),
  (41, 19, 19, 'Hotel', 19200.00, 'Confirmed'),
  (42, 20, 20, 'Flight', 4000.00, 'Cancelled'),
  (43, 20, 20, 'Hotel', 15600.00, 'Cancelled'),
  (44, 21, 4, 'Car', 5700.00, 'Confirmed'),
  (45, 22, 3, 'Flight', 6100.00, 'Confirmed'),
  (46, 22, 3, 'Flight', 6300.00, 'Confirmed'),
  (47, 22, 3, 'Hotel', 15600.00, 'Confirmed'),
  (48, 23, 15, 'Flight', 4400.00, 'Confirmed'),
  (49, 23, 15, 'Flight', 7200.00, 'Confirmed'),
  (50, 24, 12, 'Flight', 5000.00, 'Cancelled'),
  (51, 24, 12, 'Hotel', 10400.00, 'Cancelled'),
  (52, 24, 12, 'Car', 3600.00, 'Cancelled'),
  (53, 25, 6, 'Hotel', 10400.00, 'Confirmed'),
  (54, 26, 5, 'Flight', 3100.00, 'Confirmed');

-- 27 rows: Flight items (subclass)
INSERT INTO flight_item (booking_item_id, scheduled_flight_id, seat_number, ticket_number) VALUES
  (1, 1, '1A', 'TK-7001'),
  (3, 3, '2A', 'TK-7003'),
  (4, 13, '2B', 'TK-7004'),
  (6, 1, '1B', 'TK-7006'),
  (9, 5, '5A', 'TK-7009'),
  (12, 6, '6A', 'TK-7012'),
  (13, 15, '6B', 'TK-7013'),
  (16, 4, '7A', 'TK-7016'),
  (19, 1, '1C', 'TK-7019'),
  (21, 2, '10A', 'TK-7021'),
  (22, 10, '10B', 'TK-7022'),
  (26, 3, '12A', 'TK-7026'),
  (27, 13, '12B', 'TK-7027'),
  (28, 5, '13A', 'TK-7028'),
  (31, 14, '15A', 'TK-7031'),
  (32, 26, '15B', 'TK-7032'),
  (34, 11, '16A', 'TK-7034'),
  (38, 17, '18A', 'TK-7038'),
  (39, 18, '18B', 'TK-7039'),
  (40, 7, '19A', 'TK-7040'),
  (42, 22, NULL, NULL),
  (45, 23, '22A', 'TK-7045'),
  (46, 9, '22B', 'TK-7046'),
  (48, 8, '23A', 'TK-7048'),
  (49, 19, '23B', 'TK-7049'),
  (50, 24, NULL, NULL),
  (54, 20, '26A', 'TK-7054');

-- 20 rows: Hotel items (subclass)
INSERT INTO hotel_item (booking_item_id, room_id, check_in_date, check_out_date, guest_count) VALUES
  (2, 1, '2026-12-05', '2026-12-09', 2),
  (5, 6, '2026-12-05', '2026-12-11', 1),
  (7, 31, '2026-12-02', '2026-12-06', 2),
  (10, 4, '2026-12-10', '2026-12-14', 3),
  (14, 11, '2026-12-08', '2026-12-12', 2),
  (15, 12, '2026-12-01', '2026-12-04', 1),
  (17, 13, '2026-12-07', '2026-12-10', 2),
  (20, 14, '2026-12-02', '2026-12-06', 3),
  (23, 16, '2026-12-06', '2026-12-10', 2),
  (24, 17, '2026-12-03', '2026-12-07', 2),
  (29, 21, '2026-12-05', '2026-12-09', 2),
  (30, 22, '2026-12-01', '2026-12-05', 1),
  (33, 26, '2026-12-08', '2026-12-11', 2),
  (35, 3, '2026-12-04', '2026-12-08', 2),
  (37, 27, '2026-12-02', '2026-12-06', 2),
  (41, 31, '2026-12-02', '2026-12-06', 2),
  (43, 36, '2026-11-20', '2026-11-24', 2),
  (47, 10, '2026-12-10', '2026-12-14', 2),
  (51, 41, '2026-11-15', '2026-11-19', 2),
  (53, 42, '2026-12-05', '2026-12-09', 1);

-- 7 rows: Car items (subclass)
INSERT INTO car_item (booking_item_id, car_id, pickup_date, return_date) VALUES
  (8, 5, '2026-12-01', '2026-12-04'),
  (11, 5, '2026-12-10', '2026-12-13'),
  (18, 1, '2026-12-02', '2026-12-05'),
  (25, 8, '2026-12-03', '2026-12-07'),
  (36, 6, '2026-12-04', '2026-12-08'),
  (44, 10, '2026-12-01', '2026-12-04'),
  (52, 3, '2026-11-15', '2026-11-18');

-- 29 rows: Payments
INSERT INTO payment (payment_id, booking_id, amount, payment_date, method, status) VALUES
  (1, 1, 22200.00, '2026-10-20 09:31:00', 'Credit Card', 'Completed'),
  (2, 2, 15000.00, '2026-10-22 18:55:00', 'Credit Card', 'Completed'),
  (3, 2, 11800.00, '2026-11-02 10:12:00', 'Bank Transfer', 'Completed'),
  (4, 3, 15000.00, '2026-10-25 11:20:00', 'Credit Card', 'Completed'),
  (5, 3, 11250.00, '2026-11-04 09:47:00', 'Credit Card', 'Completed'),
  (6, 4, 38650.00, '2026-10-27 20:48:00', 'Credit Card', 'Completed'),
  (7, 5, 16400.00, '2026-11-01 09:06:00', 'Bank Transfer', 'Completed'),
  (8, 6, 6600.00, '2026-11-03 13:34:00', 'Cash', 'Completed'),
  (9, 7, 10800.00, '2026-11-05 10:19:00', 'Mobile Wallet', 'Failed'),
  (10, 8, 2550.00, '2026-11-06 16:58:00', 'Cash', 'Completed'),
  (11, 9, 10000.00, '2026-11-08 12:26:00', 'Credit Card', 'Completed'),
  (12, 9, 6600.00, '2026-11-19 15:03:00', 'Credit Card', 'Completed'),
  (13, 10, 18500.00, '2026-11-10 07:52:00', 'Credit Card', 'Completed'),
  (14, 11, 12400.00, '2026-11-12 19:41:00', 'Bank Transfer', 'Completed'),
  (15, 12, 10000.00, '2026-11-13 10:02:00', 'Credit Card', 'Completed'),
  (16, 13, 24600.00, '2026-11-15 14:47:00', 'Bank Transfer', 'Pending'),
  (17, 14, 20800.00, '2026-11-16 21:19:00', 'Credit Card', 'Completed'),
  (18, 15, 19050.00, '2026-11-18 12:04:00', 'Mobile Wallet', 'Completed'),
  (19, 16, 20000.00, '2026-11-20 08:29:00', 'Credit Card', 'Completed'),
  (20, 16, 17400.00, '2026-11-27 11:38:00', 'Bank Transfer', 'Completed'),
  (21, 17, 15600.00, '2026-11-21 17:18:00', 'Cash', 'Completed'),
  (22, 18, 16600.00, '2026-11-22 10:51:00', 'Credit Card', 'Completed'),
  (23, 19, 23600.00, '2026-11-24 14:12:00', 'Credit Card', 'Completed'),
  (24, 20, 14400.00, '2026-11-05 15:36:00', 'Bank Transfer', 'Completed'),
  (25, 22, 23600.00, '2026-11-27 09:18:00', 'Credit Card', 'Completed'),
  (26, 23, 11600.00, '2026-11-28 18:44:00', 'Mobile Wallet', 'Completed'),
  (27, 24, 13400.00, '2026-11-10 20:27:00', 'Credit Card', 'Completed'),
  (28, 25, 4800.00, '2026-11-29 08:57:00', 'Cash', 'Completed'),
  (29, 26, 3100.00, '2026-11-30 16:32:00', 'Credit Card', 'Completed');

-- 5 rows: Refunds
INSERT INTO refund (refund_id, booking_item_id, amount, refund_date, reason) VALUES
  (1, 7, 19200.00, '2026-11-12 10:15:00', 'Hotel cancelled by the customer'),
  (2, 42, 4000.00, '2026-11-09 09:22:00', 'Flight cancelled by the customer'),
  (3, 43, 10400.00, '2026-11-09 09:22:00', 'Hotel cancelled by the customer'),
  (4, 50, 5000.00, '2026-11-14 17:40:00', 'Flight cancelled by the customer'),
  (5, 51, 4800.00, '2026-11-14 17:40:00', 'Hotel cancelled by the customer');

-- ---------------------------------------------------------------------
-- How a cancellation is stored (there is no trigger to do it - D-55, D-61).
-- The application runs three statements for a cancelled item:
--   UPDATE booking_item SET status = 'Cancelled' WHERE booking_item_id = ?;
--   UPDATE flight_item SET seat_number = NULL, ticket_number = NULL
--    WHERE booking_item_id = ?;          -- flight items only, BR-11
--   INSERT INTO refund (booking_item_id, amount, refund_date, reason)
--    VALUES (?, ?, NOW(), ?);            -- only when money goes back
-- The rows above already show the result of those statements: bookings 3,
-- 20 and 24 hold cancelled items, and their flight items hold no seat.
-- Query Q46 proves afterwards that no cancelled flight item kept a seat.
-- ---------------------------------------------------------------------

-- =====================================================================
-- PART 3: THE THREE EXTERNAL SCHEMAS (VIEWS)
--   One view per type of user: the customer, the visa officer, the accountant.
--   Each view shows that user only what the job needs and nothing else:
--   no payment data in the first two, no passport data in the third.
--   Every column is produced by the SQL of lectures 6 and 7: joins, nested
--   queries inside FROM, GROUP BY, aggregates and comparisons. No CASE, no
--   IFNULL, no CONCAT, no date function and no subquery in the SELECT list.
-- =====================================================================
USE travelx;

-- ---------------------------------------------------------------------
-- V1 customer_trip_view  (the customer)
-- One row per booking item: the booking, the item, its status and price, the
-- traveller, the service details, and the visa position of that traveller for
-- that destination (BR-09, BR-20).
-- The traveller's latest passport and latest approved visa are picked by two
-- nested queries that group the passport and the application tables first;
-- the outer query then joins them like any other table.
-- visa_warning is a Boolean: TRUE when the rule asks for a visa and there is
-- no approved one, or the approved one expires before the arrival.
-- The application calls it with WHERE booker_id = <the customer>.
-- ---------------------------------------------------------------------
CREATE VIEW customer_trip_view AS
SELECT b.booking_id,
       b.booking_date,
       b.customer_id AS booker_id,
       bi.booking_item_id,
       bi.service_type,
       bi.status AS item_status,
       bi.price,
       t.customer_id AS traveler_id,
       t.first_name AS traveler_first_name,
       t.last_name AS traveler_last_name,
       fi.scheduled_flight_id,
       sf.departure_datetime,
       sf.arrival_datetime,
       hi.check_in_date,
       hi.check_out_date,
       ci.pickup_date,
       ci.return_date,
       vr.is_required AS visa_required,
       va.visa_expiry_date AS approved_visa_expiry,
       (vr.is_required = TRUE
        AND (va.application_id IS NULL
             OR va.visa_expiry_date < sf.arrival_datetime)) AS visa_warning
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN customer t ON t.customer_id = bi.traveler_id
LEFT OUTER JOIN flight_item fi ON fi.booking_item_id = bi.booking_item_id
LEFT OUTER JOIN scheduled_flight sf ON sf.scheduled_flight_id = fi.scheduled_flight_id
LEFT OUTER JOIN flight fl ON fl.flight_id = sf.flight_id
LEFT OUTER JOIN airport ap ON ap.airport_id = fl.arrival_airport_id
LEFT OUTER JOIN city cy ON cy.city_id = ap.city_id
LEFT OUTER JOIN hotel_item hi ON hi.booking_item_id = bi.booking_item_id
LEFT OUTER JOIN car_item ci ON ci.booking_item_id = bi.booking_item_id
LEFT OUTER JOIN (SELECT customer_id, MAX(passport_id) AS passport_id
                   FROM passport
                  GROUP BY customer_id) latest_passport
             ON latest_passport.customer_id = t.customer_id
LEFT OUTER JOIN passport pp ON pp.passport_id = latest_passport.passport_id
LEFT OUTER JOIN visa_requirement vr ON vr.nationality_country_id = pp.issuing_country_id
                                   AND vr.destination_country_id = cy.country_id
LEFT OUTER JOIN (SELECT p3.customer_id, v2.destination_country_id, MAX(v2.application_id) AS application_id
                   FROM visa_application v2
                   JOIN passport p3 ON p3.passport_id = v2.passport_id
                  WHERE v2.status = 'Approved'
                  GROUP BY p3.customer_id, v2.destination_country_id) latest_visa
             ON latest_visa.customer_id = t.customer_id
            AND latest_visa.destination_country_id = cy.country_id
LEFT OUTER JOIN visa_application va ON va.application_id = latest_visa.application_id;

-- ---------------------------------------------------------------------
-- V2 visa_officer_view  (the visa officer)
-- The applications that are still open, with the number of documents the
-- rule asks for, the number submitted and the number still missing (BR-08).
-- The rule is found through (passport country, destination) because there is
-- no foreign key to visa_requirement (D-42). Both counts are made once per
-- rule and once per application in nested queries inside FROM.
-- No payment data (VR-2).
-- ---------------------------------------------------------------------
CREATE VIEW visa_officer_view AS
SELECT va.application_id,
       c.first_name AS customer_first_name,
       c.last_name AS customer_last_name,
       pc.country_name AS passport_country,
       dc.country_name AS destination_country,
       va.application_date,
       va.status,
       va.visa_expiry_date,
       req.documents_required,
       submitted.documents_submitted,
       req.documents_required - submitted.documents_submitted AS documents_missing
FROM visa_application va
JOIN passport pp ON pp.passport_id = va.passport_id
JOIN customer c ON c.customer_id = pp.customer_id
JOIN country pc ON pc.country_id = pp.issuing_country_id
JOIN country dc ON dc.country_id = va.destination_country_id
LEFT OUTER JOIN (SELECT vr.nationality_country_id AS passport_country,
                        vr.destination_country_id AS destination_country,
                        COUNT(rd.required_document_id) AS documents_required
                   FROM visa_requirement vr
                   JOIN required_document rd ON rd.requirement_id = vr.requirement_id
                  GROUP BY vr.nationality_country_id, vr.destination_country_id) req
             ON req.passport_country = pp.issuing_country_id
            AND req.destination_country = va.destination_country_id
LEFT OUTER JOIN (SELECT application_id, COUNT(*) AS documents_submitted
                   FROM submitted_document
                  GROUP BY application_id) submitted
             ON submitted.application_id = va.application_id
WHERE va.status IN ('Draft', 'Submitted', 'Under Review', 'Missing Documents');

-- ---------------------------------------------------------------------
-- V3 accountant_view  (the accountant)
-- Per booking: the total of the confirmed items, the money received, the
-- money refunded and the balance (D-51). Each SUM is built in its own nested
-- query so that items and payments never multiply each other (D-28).
-- A booking with no completed payment, or no refund, shows NULL in that
-- column, because a SUM over no rows is NULL; the application prints it as
-- "nothing received" rather than as zero.
-- No passport data (VR-3).
-- ---------------------------------------------------------------------
CREATE VIEW accountant_view AS
SELECT b.booking_id,
       c.first_name AS booker_first_name,
       c.last_name AS booker_last_name,
       items.confirmed_total,
       paid.paid,
       refunded.refunded,
       items.confirmed_total - (paid.paid - refunded.refunded) AS balance_due
FROM booking b
JOIN customer c ON c.customer_id = b.customer_id
LEFT OUTER JOIN (SELECT bi.booking_id, SUM(bi.price) AS confirmed_total
                   FROM booking_item bi
                  WHERE bi.status = 'Confirmed'
                  GROUP BY bi.booking_id) items
             ON items.booking_id = b.booking_id
LEFT OUTER JOIN (SELECT p.booking_id, SUM(p.amount) AS paid
                   FROM payment p
                  WHERE p.status = 'Completed'
                  GROUP BY p.booking_id) paid
             ON paid.booking_id = b.booking_id
LEFT OUTER JOIN (SELECT bi2.booking_id, SUM(r.amount) AS refunded
                   FROM refund r
                   JOIN booking_item bi2 ON bi2.booking_item_id = r.booking_item_id
                  GROUP BY bi2.booking_id) refunded
             ON refunded.booking_id = b.booking_id;
-- =====================================================================
-- END OF SCRIPT
-- Expected size after a clean run (SELECT COUNT(*) on each table):
--   country 13, customer 20, airline 7, city 18, passport 23,
--   visa_requirement 25, required_document 50, visa_application 20,
--   submitted_document 52, airport 16, flight 15, scheduled_flight 27,
--   hotel 10, room_type 20, room 50, car 14, booking 26, booking_item 54,
--   flight_item 27, hotel_item 20, car_item 7, payment 29, refund 5.
--   Total: 548 rows in 23 tables.
-- =====================================================================
