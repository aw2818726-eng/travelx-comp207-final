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
