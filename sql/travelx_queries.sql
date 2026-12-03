-- Project members: Ahmed Walid Mohamed; David Tarek Rizk Khalil; Andrew Esmat Zaki Abdelmalek; Anton Hany Rady; Anas Ibrahim Gamil; Youssef Mostafa Abdelrahim Abdallah; Johnny Samir Attia
-- Faculty of Science, Ain Shams University - COMP 207 Database Systems, December 2026
-- =====================================================================
-- TravelX - QUERIES Q01..Q46 (one query = one user requirement)
-- Every query is preceded by a comment with three things: the business
-- question it answers, who asks it, and the type of SQL it uses.
-- Queries are separated by ';'. Only the SQL of lectures 6 and 7 is used:
-- SELECT-FROM-WHERE, DISTINCT, AND/OR, comparisons, BETWEEN, LIKE, IS NULL,
-- IN (list), joins (INNER, LEFT OUTER, RIGHT, multiway), nested queries in a
-- WHERE condition or inside FROM, ALL, UNION, the five aggregate functions,
-- GROUP BY and HAVING, ORDER BY, and aliases with AS.
-- Nothing else: no LIMIT, no CASE, no date or text function, no IFNULL, no
-- CONCAT, no NOT IN, no correlated subquery in the SELECT list, no CTE, no
-- window function, no stored procedure, no trigger.
-- Q01-Q32 answer business questions. Q33-Q35 are management reports.
-- Q36-Q46 are integrity checks: they must all return 0 rows on this data,
-- because no constraint (and no trigger, decision D-55) can enforce them.
-- Run after travelx_full_database.sql.
-- =====================================================================
USE travelx;


-- ---------------- Customer and passport ----------------

-- Q01 (Admin, single table + WHERE + ORDER BY): which passports expire before 1 March 2027, soonest first?
SELECT passport_id, customer_id, passport_number, expiry_date
FROM passport
WHERE expiry_date < '2027-03-01'
ORDER BY expiry_date;

-- Q02 (Admin, GROUP BY + COUNT DISTINCT): how many different customers hold a passport issued by each country?
-- DISTINCT is needed: a customer with two passports of the same country is counted once.
SELECT c.country_name, COUNT(DISTINCT p.customer_id) AS customers
FROM passport p
JOIN country c ON c.country_id = p.issuing_country_id
GROUP BY c.country_id, c.country_name
ORDER BY customers DESC;

-- Q03 (Admin, GROUP BY + HAVING): which customers hold more than one passport?
SELECT cu.customer_id, cu.first_name, cu.last_name, COUNT(*) AS passports
FROM customer cu
JOIN passport p ON p.customer_id = cu.customer_id
GROUP BY cu.customer_id, cu.first_name, cu.last_name
HAVING COUNT(*) > 1;

-- Q04 (Admin, JOIN): what are the details of each customer, and which country issued the passport?
SELECT cu.customer_id, cu.first_name, cu.last_name, cu.email, c.country_name AS passport_country, p.passport_number
FROM customer cu
JOIN passport p ON p.customer_id = cu.customer_id
JOIN country c  ON c.country_id = p.issuing_country_id
ORDER BY cu.customer_id;

-- ---------------- Visa ----------------

-- Q05 (Customer, JOIN + WHERE): which destinations does an Egyptian passport holder need a visa for, and what type of visa?
SELECT d.country_name AS destination, vr.visa_type
FROM visa_requirement vr
JOIN country n ON n.country_id = vr.nationality_country_id
JOIN country d ON d.country_id = vr.destination_country_id
WHERE n.country_name = 'Egypt' AND vr.is_required = TRUE
ORDER BY d.country_name;

-- Q06 (Customer, JOIN of 3 tables): which documents are required for an Egyptian passport holder travelling to Turkey?
SELECT rd.document_name
FROM required_document rd
JOIN visa_requirement vr ON vr.requirement_id = rd.requirement_id
JOIN country n ON n.country_id = vr.nationality_country_id
JOIN country d ON d.country_id = vr.destination_country_id
WHERE n.country_name = 'Egypt' AND d.country_name = 'Turkey';

-- Q07 (Visa Officer, GROUP BY + COUNT; view V2): how many visa applications are there in each status?
SELECT status, COUNT(*) AS applications
FROM visa_application
GROUP BY status
ORDER BY applications DESC;

-- Q08 (Visa Officer, JOIN + WHERE; view V2): which applications have the status 'Missing Documents', and who is the customer and the destination?
SELECT va.application_id, cu.first_name, cu.last_name, d.country_name AS destination, va.application_date
FROM visa_application va
JOIN passport p ON p.passport_id = va.passport_id
JOIN customer cu ON cu.customer_id = p.customer_id
JOIN country d ON d.country_id = va.destination_country_id
WHERE va.status = 'Missing Documents'
ORDER BY va.application_id;

-- Q09 (Visa Officer, nested query in FROM + GROUP BY; view V2): for each application with missing documents,
-- how many documents are still missing? missing = documents the rule asks for minus documents submitted.
-- The rule is found through (passport country, destination) because there is no FK (D-42). The number of
-- documents each rule asks for is counted once per rule in a nested query inside FROM.
SELECT va.application_id,
       req.required_documents,
       COUNT(sd.required_document_id) AS submitted_documents,
       req.required_documents - COUNT(sd.required_document_id) AS missing_documents
FROM visa_application va
JOIN passport p ON p.passport_id = va.passport_id
LEFT OUTER JOIN (SELECT vr.nationality_country_id AS passport_country,
                        vr.destination_country_id AS destination_country,
                        COUNT(rd.required_document_id) AS required_documents
                   FROM visa_requirement vr
                   JOIN required_document rd ON rd.requirement_id = vr.requirement_id
                  GROUP BY vr.nationality_country_id, vr.destination_country_id) req
             ON req.passport_country = p.issuing_country_id
            AND req.destination_country = va.destination_country_id
LEFT OUTER JOIN submitted_document sd ON sd.application_id = va.application_id
WHERE va.status = 'Missing Documents'
GROUP BY va.application_id, req.required_documents
ORDER BY va.application_id;

-- Q10 (Admin, LEFT OUTER JOIN + IS NULL): which customers applied for a Saudi Arabia visa but have no
-- confirmed flight booked for them that lands in Saudi Arabia?
-- Decisions: "has a booking" = the TRAVELER of a Confirmed flight item (cancelled items do not count);
-- destination country = the country of the arrival airport. A row with no match on the right is kept by the
-- LEFT OUTER JOIN and found by the IS NULL test, which is how the lectures ask a "never happened" question.
SELECT DISTINCT cu.customer_id, cu.first_name, cu.last_name
FROM visa_application va
JOIN passport p ON p.passport_id = va.passport_id
JOIN customer cu ON cu.customer_id = p.customer_id
JOIN country d ON d.country_id = va.destination_country_id
LEFT OUTER JOIN (SELECT bi.traveler_id
                   FROM booking_item bi
                   JOIN flight_item fi ON fi.booking_item_id = bi.booking_item_id
                   JOIN scheduled_flight sf ON sf.scheduled_flight_id = fi.scheduled_flight_id
                   JOIN flight f ON f.flight_id = sf.flight_id
                   JOIN airport a ON a.airport_id = f.arrival_airport_id
                   JOIN city ct ON ct.city_id = a.city_id
                   JOIN country c2 ON c2.country_id = ct.country_id
                  WHERE c2.country_name = 'Saudi Arabia'
                    AND bi.status = 'Confirmed') f
             ON f.traveler_id = cu.customer_id
WHERE d.country_name = 'Saudi Arabia'
  AND f.traveler_id IS NULL
ORDER BY cu.customer_id;

-- Q11 (Visa Officer, multi JOIN + date comparison): which travellers have an approved visa that expires before the arrival date of their confirmed flight to that country?
SELECT DISTINCT cu.customer_id, cu.first_name, cu.last_name, d.country_name AS destination,
       va.visa_expiry_date, DATE(sf.arrival_datetime) AS arrival_date
FROM visa_application va
JOIN passport p ON p.passport_id = va.passport_id
JOIN customer cu ON cu.customer_id = p.customer_id
JOIN country d ON d.country_id = va.destination_country_id
JOIN booking_item bi ON bi.traveler_id = cu.customer_id AND bi.status = 'Confirmed'
JOIN flight_item fi ON fi.booking_item_id = bi.booking_item_id
JOIN scheduled_flight sf ON sf.scheduled_flight_id = fi.scheduled_flight_id
JOIN flight f ON f.flight_id = sf.flight_id
JOIN airport a ON a.airport_id = f.arrival_airport_id
JOIN city ct ON ct.city_id = a.city_id
WHERE va.status = 'Approved'
  AND ct.country_id = va.destination_country_id
  AND va.visa_expiry_date < DATE(sf.arrival_datetime)
ORDER BY cu.customer_id;

-- ---------------- Flights ----------------

-- Q12 (Customer, JOIN + WHERE + ORDER BY): which scheduled flights leave Cairo (CAI) on 5 December 2026, ordered by departure time?
SELECT f.flight_number, al.airline_name, arr.iata_code AS to_airport, sf.departure_datetime, sf.arrival_datetime, sf.price
FROM scheduled_flight sf
JOIN flight f ON f.flight_id = sf.flight_id
JOIN airline al ON al.airline_id = f.airline_id
JOIN airport dep ON dep.airport_id = f.departure_airport_id
JOIN airport arr ON arr.airport_id = f.arrival_airport_id
WHERE dep.iata_code = 'CAI' AND DATE(sf.departure_datetime) = '2026-12-05' AND sf.status = 'Scheduled'
ORDER BY sf.departure_datetime;

-- Q13 (Admin, JOIN + GROUP BY): how many scheduled flights does each airline operate?
SELECT al.airline_name, COUNT(sf.scheduled_flight_id) AS scheduled_flights
FROM airline al
JOIN flight f ON f.airline_id = al.airline_id
JOIN scheduled_flight sf ON sf.flight_id = f.flight_id
GROUP BY al.airline_id, al.airline_name
ORDER BY scheduled_flights DESC;

-- Q14 (Admin, AVG + GROUP BY): what is the average scheduled-flight price per destination country?
SELECT c.country_name, AVG(sf.price) AS avg_price
FROM scheduled_flight sf
JOIN flight f ON f.flight_id = sf.flight_id
JOIN airport a ON a.airport_id = f.arrival_airport_id
JOIN city ct ON ct.city_id = a.city_id
JOIN country c ON c.country_id = ct.country_id
GROUP BY c.country_id, c.country_name
ORDER BY avg_price DESC;

-- Q15 (Admin, nested MAX): which scheduled flight is the most expensive?
SELECT sf.scheduled_flight_id, f.flight_number, sf.departure_datetime, sf.price
FROM scheduled_flight sf
JOIN flight f ON f.flight_id = sf.flight_id
WHERE sf.price = (SELECT MAX(price) FROM scheduled_flight);

-- Q16 (Admin, GROUP BY + HAVING): which scheduled flights are completely booked, where the confirmed passengers equal the capacity?
SELECT sf.scheduled_flight_id, f.flight_number, sf.departure_datetime, sf.capacity, COUNT(*) AS confirmed_passengers
FROM scheduled_flight sf
JOIN flight f ON f.flight_id = sf.flight_id
JOIN flight_item fi ON fi.scheduled_flight_id = sf.scheduled_flight_id
JOIN booking_item bi ON bi.booking_item_id = fi.booking_item_id
WHERE bi.status = 'Confirmed'
GROUP BY sf.scheduled_flight_id, f.flight_number, sf.departure_datetime, sf.capacity
HAVING COUNT(*) = sf.capacity;

-- Q17 (Admin, LEFT OUTER JOIN + IS NULL): which airports have no departing flight?
-- IS NULL is tested on the PRIMARY KEY of the right table, so it is NULL only when nothing matched.
SELECT a.airport_id, a.iata_code, a.airport_name
FROM airport a
LEFT OUTER JOIN flight f ON f.departure_airport_id = a.airport_id
WHERE f.flight_id IS NULL
ORDER BY a.iata_code;

-- ---------------- Hotels and cars ----------------

-- Q18 (Customer, JOIN + WHERE): which hotels are in Dubai, and what are their room types and nightly prices?
SELECT h.hotel_name, rt.type_name, rt.capacity, rt.price_per_night
FROM hotel h
JOIN city ct ON ct.city_id = h.city_id
JOIN room_type rt ON rt.hotel_id = h.hotel_id
WHERE ct.city_name = 'Dubai'
ORDER BY h.hotel_name, rt.price_per_night;

-- Q19 (Customer, LEFT OUTER JOIN + IS NULL): which rooms of hotel 1 are free between 30 November and
-- 6 December 2026, with no overlapping confirmed stay?
-- Overlap rule: new_in < old_out AND new_out > old_in. Cancelled stays do not block. The stays that clash are
-- collected first, and a room that does not appear in that list is free.
SELECT r.room_id, rt.type_name, r.room_number, rt.price_per_night
FROM room r
JOIN room_type rt ON rt.room_type_id = r.room_type_id
LEFT OUTER JOIN (SELECT hi.room_id
                   FROM hotel_item hi
                   JOIN booking_item bi ON bi.booking_item_id = hi.booking_item_id
                  WHERE bi.status = 'Confirmed'
                    AND '2026-11-30' < hi.check_out_date
                    AND '2026-12-06' > hi.check_in_date) busy
             ON busy.room_id = r.room_id
WHERE rt.hotel_id = 1
  AND busy.room_id IS NULL
ORDER BY rt.type_name, r.room_number;

-- Q20 (Admin, GROUP BY + HAVING + nested): which hotels have an average nightly price above the average of all room types?
SELECT h.hotel_name, AVG(rt.price_per_night) AS avg_night_price
FROM hotel h
JOIN room_type rt ON rt.hotel_id = h.hotel_id
GROUP BY h.hotel_id, h.hotel_name
HAVING AVG(rt.price_per_night) > (SELECT AVG(price_per_night) FROM room_type)
ORDER BY avg_night_price DESC;

-- Q21 (Customer, single table + WHERE + ORDER BY): which cars in Cairo cost less than 1,000 per day, cheapest first?
-- Decision D (Q21): filter by city_id so it stays a single-table query.
SELECT car_id, model_name, category, daily_price
FROM car
WHERE city_id = 1 AND daily_price < 1000
ORDER BY daily_price;

-- Q22 (Admin, GROUP BY + COUNT + AVG): how many cars are there in each category, and what is the average daily price?
SELECT category, COUNT(*) AS cars, AVG(daily_price) AS avg_daily_price
FROM car
GROUP BY category
ORDER BY avg_daily_price;

-- ---------------- Bookings ----------------

-- Q23 (Admin, JOIN + SUM + GROUP BY; view V1): for each customer, how many bookings are there and how much was spent on items that are not cancelled?
-- Only bookings with at least one active item appear (inner join): a fully cancelled booking has nothing to count.
SELECT cu.customer_id, cu.first_name, cu.last_name,
       COUNT(DISTINCT b.booking_id) AS bookings, SUM(bi.price) AS total_active_items
FROM customer cu
JOIN booking b ON b.customer_id = cu.customer_id
JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE bi.status = 'Confirmed'
GROUP BY cu.customer_id, cu.first_name, cu.last_name
ORDER BY total_active_items DESC;

-- Q24 (Customer, UNION; view V1): what are all the items of booking 4 (flight, hotel, car), the service
-- they belong to, the name of that service, its start and its end, and the status of each item?
-- The three branches produce the same five columns, which is what UNION needs.
SELECT bi.booking_item_id, 'Flight' AS service, f.flight_number AS service_name,
       sf.departure_datetime AS starts, sf.arrival_datetime AS ends, bi.status, bi.price
FROM booking_item bi
JOIN flight_item fi ON fi.booking_item_id = bi.booking_item_id
JOIN scheduled_flight sf ON sf.scheduled_flight_id = fi.scheduled_flight_id
JOIN flight f ON f.flight_id = sf.flight_id
WHERE bi.booking_id = 4
UNION
SELECT bi.booking_item_id, 'Hotel', h.hotel_name, hi.check_in_date, hi.check_out_date, bi.status, bi.price
FROM booking_item bi
JOIN hotel_item hi ON hi.booking_item_id = bi.booking_item_id
JOIN room r ON r.room_id = hi.room_id
JOIN room_type rt ON rt.room_type_id = r.room_type_id
JOIN hotel h ON h.hotel_id = rt.hotel_id
WHERE bi.booking_id = 4
UNION
SELECT bi.booking_item_id, 'Car', c.model_name, ci.pickup_date, ci.return_date, bi.status, bi.price
FROM booking_item bi
JOIN car_item ci ON ci.booking_item_id = bi.booking_item_id
JOIN car c ON c.car_id = ci.car_id
WHERE bi.booking_id = 4;

-- Q25 (Admin, GROUP BY + HAVING + COUNT DISTINCT): which bookings contain exactly all three service types (flight, hotel and car) among their active items?
-- Decision: only Confirmed items count (a cancelled hotel does not make the booking a "full package").
SELECT bi.booking_id, COUNT(DISTINCT bi.service_type) AS service_types, COUNT(*) AS active_items
FROM booking_item bi
WHERE bi.status = 'Confirmed'
GROUP BY bi.booking_id
HAVING COUNT(DISTINCT bi.service_type) = 3
ORDER BY bi.booking_id;

-- Q26 (Customer, nested; view V1): which bookings have at least one cancelled item and at least one active item, that is a partial cancellation?
SELECT b.booking_id, b.customer_id, b.booking_date
FROM booking b
WHERE b.booking_id IN (SELECT booking_id FROM booking_item WHERE status = 'Cancelled')
  AND b.booking_id IN (SELECT booking_id FROM booking_item WHERE status = 'Confirmed')
ORDER BY b.booking_id;

-- Q27 (Admin, self-JOIN on customer): which travellers were booked by someone else, and who booked for them?
SELECT DISTINCT trav.customer_id AS traveler_id, trav.first_name AS traveler_first_name,
       trav.last_name AS traveler_last_name, booker.customer_id AS booker_id,
       booker.first_name AS booker_first_name, booker.last_name AS booker_last_name
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN customer trav ON trav.customer_id = bi.traveler_id
JOIN customer booker ON booker.customer_id = b.customer_id
WHERE trav.customer_id <> booker.customer_id
ORDER BY booker.customer_id, trav.customer_id;

-- Q28 (Accountant, JOIN + SUM + nested query in FROM; view V3): for each booking, what is the total of the
-- active items, the amount paid, the amount refunded and the balance?
-- Each SUM is built in its OWN nested query and joined afterwards: adding items and payments to one query
-- would multiply the totals (D-28). remaining = active total - (paid - refunded). It can be negative.
-- A booking with no completed payment, or with no refund, shows NULL for that column: SUM over no rows is
-- NULL, and the lectures treat NULL as "unknown" rather than as zero.
SELECT b.booking_id, cu.first_name AS booker_first_name, cu.last_name AS booker_last_name,
       items.active_total, paid.paid, refunded.refunded,
       items.active_total - (paid.paid - refunded.refunded) AS remaining
FROM booking b
JOIN customer cu ON cu.customer_id = b.customer_id
LEFT OUTER JOIN (SELECT bi.booking_id, SUM(bi.price) AS active_total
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
             ON refunded.booking_id = b.booking_id
ORDER BY b.booking_id;

-- Q29 (Accountant, GROUP BY + SUM; view V3): what is the total of completed payments for each payment method?
SELECT method, COUNT(*) AS payments, SUM(amount) AS total_paid
FROM payment
WHERE status = 'Completed'
GROUP BY method
ORDER BY total_paid DESC;

-- Q30 (Accountant, JOIN; view V3): what are the refunds, which cancelled item does each belong to, and what was the reason?
SELECT r.refund_id, bi.booking_id, bi.booking_item_id, bi.service_type, bi.price AS item_price, r.amount AS refunded, r.refund_date, r.reason
FROM refund r
JOIN booking_item bi ON bi.booking_item_id = r.booking_item_id
ORDER BY r.refund_date;

-- Q31 (Admin, RIGHT JOIN + GROUP BY): how many visa applications were made for each country as a destination, including the countries with none (shown as zero)?
-- COUNT(va.application_id), not COUNT(*), so countries without applications show 0.
SELECT c.country_name, COUNT(va.application_id) AS applications
FROM visa_application va
RIGHT JOIN country c ON c.country_id = va.destination_country_id
GROUP BY c.country_id, c.country_name
ORDER BY applications DESC, c.country_name;

-- Q32 (Customer, nested > ALL): which scheduled flights are priced higher than every scheduled flight of EgyptAir?
-- EgyptAir has data and no NULL prices (price is NOT NULL), so > ALL is safe: an empty subquery would let every row pass.
SELECT sf.scheduled_flight_id, f.flight_number, sf.departure_datetime, sf.price
FROM scheduled_flight sf
JOIN flight f ON f.flight_id = sf.flight_id
WHERE sf.price > ALL (SELECT sf2.price
                      FROM scheduled_flight sf2
                      JOIN flight f2 ON f2.flight_id = sf2.flight_id
                      JOIN airline a2 ON a2.airline_id = f2.airline_id
                      WHERE a2.airline_name = 'EgyptAir')
ORDER BY sf.price DESC;

-- ---------------- Management reports ----------------

-- Q33 (Admin, GROUP BY + HAVING with a nested query): which destination(s) received the most visa applications?
-- "The most" is asked as "at least as many as every other destination", which needs no LIMIT: the nested query
-- returns the count of every destination and ALL compares the group with all of them.
SELECT d.country_name AS destination, COUNT(*) AS applications
FROM visa_application va
JOIN country d ON d.country_id = va.destination_country_id
GROUP BY d.country_id, d.country_name
HAVING COUNT(*) >= ALL (SELECT COUNT(*)
                          FROM visa_application va2
                         GROUP BY va2.destination_country_id)
ORDER BY destination;

-- Q34 (Accountant, GROUP BY): how much money was actually received through each payment method, counting
-- completed payments only? The month-by-month report of the first draft needed a date function, which the
-- lectures do not teach; the same money is reported by method instead, which GROUP BY answers directly.
SELECT method,
       COUNT(*) AS payments,
       SUM(amount) AS received
FROM payment
WHERE status = 'Completed'
GROUP BY method
ORDER BY received DESC;

-- Q35 (Admin, GROUP BY on two nested queries): how many items were cancelled in each service type, next to
-- the number of items that service type has in total?
-- Two nested queries count the same table in two different ways, and the join puts the two counts side by
-- side. A rate would need a division and a CASE, neither of which the lectures teach; the two counts show the
-- same thing and the reader can compare them.
SELECT cancelled.service_type, cancelled.cancelled_items, all_items.all_items
FROM (SELECT service_type, COUNT(*) AS cancelled_items
        FROM booking_item
       WHERE status = 'Cancelled'
       GROUP BY service_type) cancelled
JOIN (SELECT service_type, COUNT(*) AS all_items
        FROM booking_item
       GROUP BY service_type) all_items
  ON all_items.service_type = cancelled.service_type
ORDER BY cancelled.cancelled_items DESC, cancelled.service_type;

-- Q36 (Admin, check BR-04, fixed date window): is there an international flight item departing on or after
-- 1 December 2026 whose traveller holds no passport that is still valid on 1 June 2027, six months after the
-- latest arrival that window can produce? The first draft compared against CURDATE() and added six months to
-- each arrival with a date function; the lectures teach neither, so the check states the two dates itself.
-- D-60: this is a warning list, not a constraint.
SELECT bi.booking_item_id, bi.traveler_id, sf.arrival_datetime,
       co1.country_name AS from_country, co2.country_name AS to_country
FROM booking_item bi
JOIN flight_item fi        ON fi.booking_item_id = bi.booking_item_id
JOIN scheduled_flight sf   ON sf.scheduled_flight_id = fi.scheduled_flight_id
JOIN flight f              ON f.flight_id = sf.flight_id
JOIN airport a1            ON a1.airport_id = f.departure_airport_id
JOIN airport a2            ON a2.airport_id = f.arrival_airport_id
JOIN city c1               ON c1.city_id = a1.city_id
JOIN city c2               ON c2.city_id = a2.city_id
JOIN country co1           ON co1.country_id = c1.country_id
JOIN country co2           ON co2.country_id = c2.country_id
LEFT OUTER JOIN (SELECT p.customer_id
                   FROM passport p
                  WHERE p.expiry_date >= '2027-06-01') valid_passport
             ON valid_passport.customer_id = bi.traveler_id
WHERE bi.status = 'Confirmed'
  AND c1.country_id <> c2.country_id
  AND sf.departure_datetime >= '2026-12-01'
  AND valid_passport.customer_id IS NULL
ORDER BY bi.booking_item_id;

-- Q37 (Admin, check BR-15): are there two confirmed stays that overlap on the same room? The check-out day
-- is free for a new check-in, so back-to-back stays are not reported. Cancelled items never block a room.
SELECT h1.booking_item_id AS item_a, h2.booking_item_id AS item_b, h1.room_id,
       h1.check_in_date, h1.check_out_date, h2.check_in_date AS other_check_in, h2.check_out_date AS other_check_out
FROM hotel_item h1
JOIN hotel_item h2      ON h2.room_id = h1.room_id AND h2.booking_item_id < h1.booking_item_id
JOIN booking_item b1    ON b1.booking_item_id = h1.booking_item_id
JOIN booking_item b2    ON b2.booking_item_id = h2.booking_item_id
WHERE b1.status = 'Confirmed' AND b2.status = 'Confirmed'
  AND h1.check_in_date < h2.check_out_date
  AND h1.check_out_date > h2.check_in_date
ORDER BY h1.room_id, h1.check_in_date;

-- Q38 (Accountant, check BR-24): is there a refund above the price of its item, or a refund on an item that is not cancelled?
SELECT r.refund_id, r.booking_item_id, r.amount AS refunded, bi.price AS item_price, bi.status
FROM refund r
JOIN booking_item bi ON bi.booking_item_id = r.booking_item_id
WHERE r.amount > bi.price OR bi.status <> 'Cancelled';

-- Q39 (Admin, check specialisation): is there a booking item whose service_type does not match exactly one
-- subclass row? The three subclass tables are joined once, and IS NULL / IS NOT NULL says whether the row
-- exists, which is the test the lectures use instead of NOT IN.
SELECT bi.booking_item_id, bi.service_type
FROM booking_item bi
LEFT OUTER JOIN flight_item fi ON fi.booking_item_id = bi.booking_item_id
LEFT OUTER JOIN hotel_item hi  ON hi.booking_item_id = bi.booking_item_id
LEFT OUTER JOIN car_item ci    ON ci.booking_item_id = bi.booking_item_id
WHERE (bi.service_type = 'Flight' AND fi.booking_item_id IS NULL)
   OR (bi.service_type = 'Hotel'  AND hi.booking_item_id IS NULL)
   OR (bi.service_type = 'Car'    AND ci.booking_item_id IS NULL)
   OR (bi.service_type <> 'Flight' AND fi.booking_item_id IS NOT NULL)
   OR (bi.service_type <> 'Hotel'  AND hi.booking_item_id IS NOT NULL)
   OR (bi.service_type <> 'Car'    AND ci.booking_item_id IS NOT NULL);

-- Q40 (Admin, check BR-18): is there a booking with no item at all? The LEFT OUTER JOIN keeps the booking
-- and leaves the item columns empty, and IS NULL finds it.
SELECT b.booking_id, b.booking_date
FROM booking b
LEFT OUTER JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE bi.booking_id IS NULL;

-- Q41 (Admin, check D-42): is there an application whose (passport country, destination) pair has no visa
-- rule, or a rule that says no visa is needed? The link goes through the passport, there is no foreign key.
-- A LEFT OUTER JOIN that only matches a rule asking for a visa leaves the pair with no match, and IS NULL
-- reports it.
SELECT va.application_id, p.issuing_country_id, va.destination_country_id
FROM visa_application va
JOIN passport p ON p.passport_id = va.passport_id
LEFT OUTER JOIN visa_requirement vr ON vr.nationality_country_id = p.issuing_country_id
                                   AND vr.destination_country_id = va.destination_country_id
                                   AND vr.is_required = TRUE
WHERE vr.requirement_id IS NULL;

-- Q42 (Admin, check BR-12): is there a scheduled flight carrying more confirmed passengers than its capacity?
SELECT sf.scheduled_flight_id, sf.capacity, COUNT(*) AS confirmed_passengers
FROM scheduled_flight sf
JOIN flight_item fi   ON fi.scheduled_flight_id = sf.scheduled_flight_id
JOIN booking_item bi  ON bi.booking_item_id = fi.booking_item_id
WHERE bi.status = 'Confirmed'
GROUP BY sf.scheduled_flight_id, sf.capacity
HAVING COUNT(*) > sf.capacity;

-- Q43 (Admin, check BR-14): is there a stay with more guests than the capacity of the room type?
SELECT hi.booking_item_id, hi.guest_count, rt.capacity
FROM hotel_item hi
JOIN room r       ON r.room_id = hi.room_id
JOIN room_type rt ON rt.room_type_id = r.room_type_id
WHERE hi.guest_count > rt.capacity;

-- Q44 (Admin, check BR-16): are there two confirmed car rentals that overlap on the same car?
SELECT c1.booking_item_id AS item_a, c2.booking_item_id AS item_b, c1.car_id,
       c1.pickup_date, c1.return_date, c2.pickup_date AS other_pickup, c2.return_date AS other_return
FROM car_item c1
JOIN car_item c2     ON c2.car_id = c1.car_id AND c2.booking_item_id < c1.booking_item_id
JOIN booking_item b1 ON b1.booking_item_id = c1.booking_item_id
JOIN booking_item b2 ON b2.booking_item_id = c2.booking_item_id
WHERE b1.status = 'Confirmed' AND b2.status = 'Confirmed'
  AND c1.pickup_date < c2.return_date
  AND c1.return_date > c2.pickup_date
ORDER BY c1.car_id, c1.pickup_date;

-- Q45 (Visa Officer, check D-58): is there a submitted document that belongs to a rule other than the rule
-- of its application (nationality = passport country, destination)? No constraint can stop this.
SELECT sd.application_id, sd.required_document_id, rd.requirement_id
FROM submitted_document sd
JOIN visa_application va  ON va.application_id = sd.application_id
JOIN passport p           ON p.passport_id = va.passport_id
JOIN required_document rd ON rd.required_document_id = sd.required_document_id
JOIN visa_requirement vr  ON vr.requirement_id = rd.requirement_id
WHERE vr.nationality_country_id <> p.issuing_country_id
   OR vr.destination_country_id <> va.destination_country_id;

-- Q46 (Admin, check D-23 / D-55): is there a cancelled flight item that still holds a seat or a ticket number?
-- There is no trigger to clear them, so this query proves the manual cancellation procedure was followed.
SELECT fi.booking_item_id, fi.seat_number, fi.ticket_number
FROM flight_item fi
JOIN booking_item bi ON bi.booking_item_id = fi.booking_item_id
WHERE bi.status = 'Cancelled'
  AND (fi.seat_number IS NOT NULL OR fi.ticket_number IS NOT NULL);
