# TRAVELX: THE DATABASE EXPLAINED

A study guide for the project discussion. It follows the order the discussion usually takes: what the system covers, the EER model, how the model became 23 tables, the normalisation argument, and the questions that come up most often. Every statement here can be checked against the report, the EER diagram and the two SQL scripts of the submission.

## Contents

- 1. What the system is
- 1.1 Three jobs inside one trip
- 1.2 One `booking`, many items
- 1.3 Why the data has to be in a database
- 1.4 Scope, actors and numbers
- 1.5 Two examples from the data
- 2. The EER model
- 2.1 The 23 entity types, and why each exists
- 2.2 The relationship types, one by one
- 2.3 The recursive relationship
- 2.4 The weak entity
- 2.5 The specialisation on `booking_item`
- 2.6 What was deliberately left out
- 3. From the EER to the 23 tables
- 3.1 The mapping rules used
- 3.2 Where the keys came from
- 3.3 `RESTRICT` and `CASCADE`
- 3.4 The constraints that live in the schema
- 3.5 The rules no constraint can hold
- 3.6 The 23 tables at a glance
- 4. Normalisation
- 4.1 The 3NF argument
- 4.2 The `room` table: 3NF but not BCNF
- 4.3 Why `booking_item.price` is stored
- 4.4 Country through `city`
- 4.5 What the design refuses to store
- 4.6 What normalisation costs
- 5. The questions most likely to be asked
- Why third normal form and not Boyce-Codd?
- There are no triggers. What stops a double `booking`?
- How is a cancellation stored?
- Why is the price duplicated on the item?
- Can a `customer` exist without a `booking`, or a `booking` without an item?
- Is the participation in the subclass tables total?
- Why are there two tables for flights?
- Why surrogate keys everywhere?
- Where is the visa rule of an application stored?
- What are the three views for?
- How do you know the data is consistent?
- Why is there no invoice, no ticket table and no seat table?
- What are the limitations you would fix first?

## 1. What the system is

### 1.1 Three jobs inside one trip

Anyone planning a trip abroad is doing three jobs at once. There is the paperwork: a `passport` that has to stay valid, and a visa that may or may not be needed depending on where the traveller is from and where they are going. There is the travel itself: a `flight`, a `hotel` `room`, sometimes a `car`. And there is the money: a deposit today, the rest before departure, a `refund` if the plan changes.

Each of those jobs has its own rules, and the agency lives with the result. A `customer` books a `flight` to Jeddah in December with an approved visa that expires two days before the plane lands. Two employees sell the same `hotel` `room` for the same nights on the same afternoon. A `customer` cancels the `hotel` but keeps the `flight`, and months later nobody can say how much was paid, how much came back and what is still owed. None of these are exotic mistakes. They are what happens when the facts of a trip are spread over notebooks, chat messages and three spreadsheets.

TravelX keeps the whole trip in one relational database (MySQL 8).

### 1.2 One `booking`, many items

The central idea is simple. A `customer` makes one `booking`, and the `booking` holds items. An item is one service: a `flight`, a `hotel` stay, a `car` rental. Three things belong to the item and not to the `booking`:

- The traveller. The person who books is not always the person who flies, and a `booking` can carry several travellers.
- The price. Each item has its own price, frozen at the moment of `booking`.
- The status. Each item is Confirmed or Cancelled on its own, so one item can be cancelled while the rest of the trip stands.

The `booking` itself carries only who booked it and when. It has no total and no status column, because both are consequences of its items and its payments, and a stored consequence goes stale the moment an item is cancelled.

### 1.3 Why the data has to be in a database

The rules of this business are rules about data, and a database can hold them where a spreadsheet cannot:

- A seat on a scheduled `flight` belongs to one passenger. A unique constraint says so.
- A `payment` cannot be zero or negative. A check constraint says so.
- A cancelled item carries at most one `refund`. A unique constraint says so.
- A visa rule exists once per (nationality, destination) pair. A unique constraint says so.

The same database answers the questions the business asks every day. Which passports expire before a given date? Which customers applied for a Saudi visa but have no `flight` that lands in Saudi Arabia? Which scheduled flights are sold out? Which bookings mix a cancelled item with a live one? For every `booking`, what was charged, what was paid and what is left? Those are 46 questions in total, and each one is a query.

### 1.4 Scope, actors and numbers

The system serves four kinds of user. The `customer` or traveller registers, books, pays and applies for a visa; the `customer` sees their own bookings, every item with its status, and a visa warning. The visa officer reviews applications and missing documents, and sees no `payment` data. The accountant follows payments and refunds, and sees no `passport` data. The administrator loads flights, hotels, cars, airports and prices, and runs the management queries.

Suppliers, embassies and the `payment` gateway are outside parties: they send data, they do not use the system. Baggage, meals, group bookings and `payment` gateways are out of scope.

The delivered database contains 23 tables, 30 foreign keys, 3 views and 548 rows of sample data, and the conceptual model behind it has 23 entity types and 28 relationships. There are no triggers. The 46 queries split into 32 business questions, 3 management reports and 11 integrity checks.

### 1.5 Two examples from the data

The sample data was built so that every query says something a reader can follow. Two cases show what the design buys.

Karim Hassan holds an approved Saudi visa that expires on 5 December 2026, and his confirmed `flight` lands in Jeddah on 7 December 2026. Query `Q11` returns him, because the query compares the visa expiry with the arrival time of the `flight`. Nobody finds that by reading a spreadsheet row: it needs the `passport`, the application, the item, the scheduled `flight` and the `airport`, joined.

Booking 3 was paid 26,250 in two instalments for three items. The `hotel` (19,200) and the `car` (2,850) were cancelled, and a `refund` of 19,200 was issued for the `hotel`. The confirmed `flight` costs 4,200, so the balance is 4,200 minus (26,250 minus 19,200), which is minus 2,850: the `customer` has paid 2,850 more than the live items are worth, and that difference is the cancellation fee on the `car`. A number like that is either explainable or it is a complaint. It is explainable only because every `payment` and every `refund` has its own row.

## 2. The EER model

The conceptual diagram is drawn in the Chen style: entity types as rectangles, attributes inside them with the key marked PK, relationship types as named lines with a 1 or an N at each end, the weak entity in a double rectangle, and the specialisation as a circle marked d. The figure states the cardinalities only. The minimum side of each relationship is decided by the schema, and section 2.2 says where each one falls.

### 2.1 The 23 entity types, and why each exists

An entity type is in the model because it is a thing the business talks about separately, not because a table was needed. The list below is the whole model.

| Entity type | Details |
| --- | --- |
| `country` | (name, ISO code). Used three ways at once: as a nationality, as a destination, and as the issuer of a `passport`. One row serves all three, so the three cannot disagree. |
| `city` | (name, its `country`). The link between a place and its `country`, and the thing an `airport`, a `hotel` and a `car` belong to. |
| `airport` | (IATA code, name, `city`). A `flight` departs from and arrives at airports, not at cities. |
| `airline` | (name). A `flight` points at one row instead of repeating a string. |
| `customer` | (name, email, phone, date of birth). Every person in the system: bookers, travellers and companions are the same kind of thing. |
| `passport` | (number, issue and expiry date, holder, issuing `country`). A person can hold several passports, and each one is a document with its own number and dates. Nationality is read from the `passport`, never stored on the `customer`. |
| `visa_requirement` | (is a visa required, visa type). One rule per (nationality, destination) pair. A rule is not an application: it is the standing answer for that pair. |
| `required_document` | (document name, its rule). The list of papers a rule asks for. Several documents per rule, so it cannot be a column. |
| `visa_application` | (date, status, visa expiry). One attempt, by one `passport`, for one destination. |
| `submitted_document` | (submission date). Which documents actually arrived for one application. It has no key of its own: see 2.4. |
| `flight` | (`flight` number, `airline`, departure and arrival `airport`). The fixed route: a number between two airports, with no date. |
| `scheduled_flight` | (departure and arrival time, capacity, price, status). That route on a date, with the seat capacity and the price that belong to that date. |
| `hotel` | (name, address, `city`). |
| `room_type` | (type name, nightly price, capacity). The sellable unit a `hotel` offers: a price and a capacity per type. |
| `room` | (`room` number, `hotel`, type). The physical `room` that a stay occupies. Two rooms of the same type are still two rooms. |
| `car` | (plate, model, category, daily price, `city`). |
| `booking` | (booker, `booking` date). The container of the trip. |
| `booking_item` | (service type, traveller, price, status). One service inside a `booking`, with its own traveller, price and status. The superclass of the specialisation. |
| `flight_item` | (scheduled `flight`, seat, ticket). The `flight` detail of an item. |
| `hotel_item` | (`room`, check-in, check-out, guests). The `hotel` detail of an item. |
| `car_item` | (`car`, pickup, return). The `car` detail of an item. |
| `payment` | (amount, date, method, status). Money coming in. A `booking` can carry several payments, in instalments. |
| `refund` | (amount, date, reason). Money going back, on one cancelled item. |

Two splits in that table do most of the work, and both are worth being able to defend.

The first is `flight` against `scheduled_flight`. A `flight` number is a route that exists every week: MS101 from Cairo to Dubai. What a `customer` buys is that route on 5 December at 08:00, with 3 seats at 4,200. Capacity, price and status change per date, so they cannot live on the route. Putting them there would mean either one row per route per date in the same table (and then the `flight` number is repeated, with no guarantee the repeats agree) or a price that changes for everyone the moment the next departure is priced. The route is the thing that has a number; the dated instance is the thing that has seats and a price.

The second is `room_type` against `room`. A `hotel` sells "Deluxe Room at 4,500 a night, sleeps 2" and owns three physical rooms of that type. The price belongs to the type, the occupancy belongs to the physical `room`. Without the split, the nightly price would be repeated on every `room` and would drift.

### 2.2 The relationship types, one by one

Each row gives the cardinality, the participation, and the rule it carries. "Total" means every instance of that entity type must take part; "partial" means it may not. In the schema, the minimum side is exactly the `NOT NULL` or `NULL` of the foreign key.

Geography and reference data

| Group | Relationship | Cardinality, participation and rule |
| --- | --- | --- |
| Geography and reference data | `COUNTRY`, `CITY` (has) | 1:N. Total on the `city` side, partial on the `country` side. One `country` has many cities; each `city` belongs to exactly one `country`. `city.country_id` is `NOT NULL`, so a `city` without a `country` cannot exist. A `country` with no `city` recorded yet can. |
| Geography and reference data | `CITY`, `AIRPORT` | 1:N. Total on the `airport` side. An `airport` is in one `city`; a `city` may have several airports or none. `airport.city_id` is `NOT NULL`. |
| Geography and reference data | `CITY`, `HOTEL` | 1:N. Total on the `hotel` side. Same shape: a `hotel` is in one `city`, a `city` may have no `hotel`. |
| Geography and reference data | `CITY`, `CAR` | 1:N. Total on the `car` side. A `car` is rented in one `city`. Pickup and return stay in that `city`, which is why the `car` carries one `city` and the dates live on the item. |
| People and paperwork | `CUSTOMER`, `PASSPORT` (holds) | 1:N. Total on the `passport` side, partial on the `customer` side. A `customer` may hold several passports; each `passport` belongs to one `customer`. Companions are customers with no `passport` on file, which is why `passport.customer_id` is `NOT NULL` but `customer` has no matching column. |
| People and paperwork | `COUNTRY`, `PASSPORT` (issues) | 1:N. Total on the `passport` side. Each `passport` is issued by one `country`. `UNIQUE` (`issuing_country_id`, `passport_number`) makes a number unique inside the `country` that issued it, not worldwide. |
| People and paperwork | `PASSPORT`, `VISA_APPLICATION` (used in) | 1:N. Total on the application side. An application is made with one `passport`; a `passport` can carry several applications over time. |
| People and paperwork | `COUNTRY`, `VISA_APPLICATION` (destination) | 1:N. Total on the application side. Each application names one destination `country`. |
| Visa rules | `COUNTRY`, `VISA_REQUIREMENT`, twice (nationality, destination) | 1:N each way; together a many-to-many relationship of `country` with itself. The recursive relationship of 2.3, resolved by the associative entity `visa_requirement`. |
| Visa rules | `VISA_REQUIREMENT`, `REQUIRED_DOCUMENT` (lists) | 1:N. Total on the document side, partial on the rule side. A rule asks for several documents; each document belongs to one rule. A rule can exist before its list is filled in. |
| Visa rules | `VISA_APPLICATION`, `SUBMITTED_DOCUMENT` (has, identifying) | 1:N. Total on both sides. The identifying relationship of the weak entity in 2.4: a submitted document cannot exist without the application that owns it. |
| Visa rules | `REQUIRED_DOCUMENT`, `SUBMITTED_DOCUMENT` (fulfilled by) | 1:N. Total on the submitted side. The same submitted row also names the document it satisfies, which is what lets the visa officer compare required with submitted for one rule. |
| Flights | `AIRLINE`, `FLIGHT` (operates) | 1:N. Total on the `flight` side. A `flight` belongs to one `airline`; an `airline` operates many flights. |
| Flights | `AIRPORT`, `FLIGHT` (departs from) and `AIRPORT`, `FLIGHT` (arrives at) | 1:N each. Total on the `flight` side. Two relationships between the same pair of entity types, because a `flight` has two different airports and the two ends answer different questions. A check constraint says the two airports are different. |
| Flights | `FLIGHT`, `SCHEDULED_FLIGHT` (scheduled as) | 1:N. Total on the scheduled side. A route flies on many dates; each dated departure belongs to one route. `UNIQUE` (`flight_id`, `departure_datetime`) stops a route being scheduled twice at the same moment. |
| Flights | `SCHEDULED_FLIGHT`, `FLIGHT_ITEM` (reserved by) | 1:N. Total on the item side. A dated departure is bought by many items; each item names one. |
| Hotels and cars | `HOTEL`, `ROOM_TYPE` (offers) | 1:N. Total on the `room_type` side. `UNIQUE` (`hotel_id`, `type_name`) means a `hotel` has one Deluxe Room price, not three. |
| Hotels and cars | `ROOM_TYPE`, `ROOM` (contains) | 1:N. Total on the `room` side, partial on the type side. A type has several physical rooms; each `room` has one type. A type can exist before its rooms are numbered. |
| Hotels and cars | `ROOM`, `HOTEL_ITEM` (reserved by) | 1:N. Total on the item side. A `room` is occupied by many stays over time; each stay names one `room`. |
| Hotels and cars | `CAR`, `CAR_ITEM` (rented by) | 1:N. Total on the item side. A `car` is rented many times; each rental names one `car`. |
| Booking and money | `CUSTOMER`, `BOOKING` (books) | 1:N. Total on the `booking` side, partial on the `customer` side. One `customer` makes many bookings; each `booking` belongs to exactly one `customer`. `booking.customer_id` is `NOT NULL`. |
| Booking and money | `BOOKING`, `BOOKING_ITEM` (contains) | 1:N. Total on the item side, partial on the `booking` side. A `booking` holds several items; each item belongs to exactly one `booking`. The partial side is a real gap: `Q40` looks for a `booking` with no item at all. |
| Booking and money | `CUSTOMER`, `BOOKING_ITEM` (travels) | 1:N. Total on the item side, partial on the `customer` side. The traveller of an item, who need not be the booker. `booking_item.traveler_id` is `NOT NULL`. |
| Booking and money | `BOOKING`, `PAYMENT` (paid by) | 1:N. Total on the `payment` side, partial on the `booking` side. A `booking` may be paid in instalments; each `payment` belongs to one `booking`. A `booking` can exist before its first `payment`. |
| Booking and money | `BOOKING_ITEM`, `REFUND` (refunded by) | 1:N as drawn; the schema makes it 1 to at most 1. The diagram draws the general shape, and `UNIQUE` (`booking_item_id`) tightens it: an item carries at most one `refund`. Total on the `refund` side, since a `refund` cannot exist without the item it belongs to. |

Two things are worth saying out loud in the discussion. First, the direction of every 1:N is decided by where the foreign key sits: the key of the "one" side is copied into the "many" side. Second, a relationship can be total at one end and partial at the other, and that is the normal case here: every `booking` item must have a `booking`, but not every `booking` has to have an item yet.

### 2.3 The recursive relationship

A `country` can require a visa from the citizens of another `country`. The relationship therefore involves one entity type twice: once as the nationality of the traveller, once as the destination. In the diagram it appears as two lines from `COUNTRY` to `VISA_REQUIREMENT`, one labelled nationality and one labelled destination, both 1:N. Read together they are a many-to-many relationship of `country` with itself: many nationalities can need a visa for one destination, and one nationality can need visas for many destinations.

A many-to-many relationship cannot be stored as a pair of foreign keys, so it is resolved by an associative entity, `visa_requirement`, which becomes a table with two foreign keys to `country` and one rule per pair. Three constraints make the rule behave:

- `UNIQUE` (`nationality_country_id`, `destination_country_id`) is what makes it one rule per pair, rather than several rows that might disagree.
- `CHECK` (`nationality_country_id` <> `destination_country_id`) removes the meaningless row "Egyptians need a visa for Egypt".
- `CHECK` ((`is_required` = `TRUE` AND `visa_type` IS `NOT NULL`) OR (`is_required` = `FALSE` AND `visa_type` IS `NULL`)) keeps the two columns consistent: a rule that needs no visa cannot name a visa type, and a rule that needs one must.

The sample data holds 25 rules, mostly Egyptian `passport` holders travelling out, with two rows (United Kingdom to France, United Kingdom to Spain) that say no visa is needed. Those two rows are the reason the check exists: without them, "no rule" and "no visa needed" would look the same, and the query that asks which destinations need a visa could not tell them apart.

### 2.4 The weak entity

`submitted_document` has no key of its own. A row means "this application supplied this required document on this date", and none of those three facts is an identifier by itself: the same document name is submitted by many applications, and the same application submits many documents. What identifies the row is the pair (the application it belongs to, the document it satisfies), and that pair is the primary key.

- The owner is `visa_application`, through the identifying relationship drawn as "has (identifying)".
- The partial key is the required document: it distinguishes the rows of one application but cannot identify a row alone.
- The full key is (`application_id`, `required_document_id`).
- Participation is total on both sides. A submitted row cannot exist without its application (the `application_id` column is part of the primary key, so it cannot be `NULL`) and cannot exist without the document it satisfies.

The second foreign key, to `required_document`, is not the identifying one, but it does real work: it is what allows the visa officer's view to compare documents required with documents submitted for the same rule. Without this entity the database could record that an application exists but not whether it is complete, which is the whole job of the visa officer.

One consequence is worth knowing: because the document is named by a row of `required_document`, a document can be submitted against a document that belongs to a different rule than the application's own. No foreign key can stop that, so `Q45` checks it.

### 2.5 The specialisation on `booking_item`

A `booking` item is exactly one of three things, and each of the three carries detail the other two do not: a `flight` item has a scheduled `flight`, a seat and a ticket number; a `hotel` item has a `room`, two dates and a guest count; a `car` item has a `car` and two dates.

The specialisation is:

- Superclass: `BOOKING_ITEM`, with the attributes every item shares: the `booking` it belongs to, the traveller, the price, the status, and `service_type`.
- Subclasses: `FLIGHT_ITEM`, `HOTEL_ITEM`, `CAR_ITEM`.
- Defining attribute: `service_type`, whose values are 'Flight', 'Hotel' and 'Car'.
- Disjoint: an item is one of the three, never two. A `flight` item and a `hotel` item are not the same row.
- Total: every item is one of the three. There is no "other" item.

The mapping used is the one the lectures call option 8A: the superclass becomes a table, each subclass becomes a table, and the subclass takes the superclass key as its own primary key and as a foreign key back to the superclass. So `flight_item.booking_item_id` is both the primary key of `flight_item` and a foreign key to `booking_item`, and the same for the other two. The three subclass foreign keys cascade, because deleting an item should take its detail row with it.

What would break under the alternatives:

- One wide table for all items, with the `flight`, `hotel` and `car` columns side by side. Every row would then carry many empty columns, and no constraint could say that a seat number is filled only when the service is a `flight`, or that a `hotel` item must have a check-out date. The columns would have to become nullable, and the meaning of "an item" would blur into "a row with some columns filled".
- Three separate item tables with no superclass. A `booking` would no longer have one list of items. `Q24` (all items of one `booking`, by `UNION`), `Q25` (bookings with all three service types), `Q26` (bookings that mix a cancelled and a live item) and `Q40` (bookings with no item) all read `booking_item` as the single place where an item exists. Without the superclass, each of those queries would need three branches and a union, and the price, traveller and status would be repeated in three tables with three chances to disagree.
- A nullable superclass with a type column and no subclass tables would lose the per-service attributes, or force them onto the superclass.

The price of the chosen design is that the database cannot enforce totality or disjointness by itself: a row in `booking_item` could exist with no subclass row, or with two. That is why `Q39` exists. It joins the three subclass tables once and reports any item whose `service_type` does not match exactly one of them. On the sample data it returns no rows.

### 2.6 What was deliberately left out

Four things a designer might expect are missing on purpose, and the reason for each is the same: a table that holds no fact of its own.

- No ticket entity. The ticket number is an attribute of the `flight` item, with a unique constraint on it. A ticket table would hold the same number plus a foreign key back to the item, and nothing else.
- No seat table. The seat is an attribute of the `flight` item, and the pair (scheduled `flight`, seat number) is unique. A seat table would need one row per seat per departure, invented rows for seats nobody booked, and the same uniqueness rule anyway.
- No invoice. The amount owed is a calculation over the items and the payments, and it is computed in the accountant view and in `Q28`. An invoice row would be a second copy of a number that the items already determine.
- No rental office. A `car` belongs to a `city`. An office would add a level of place between the `car` and the `city` without changing any answer the business asks for.

The same discipline explains what is not stored on the tables: no `booking` total, no `booking` status, no passenger count, no `hotel` rating. Each of them is a query away, and each of them would be a second copy that can disagree with the rows it was computed from.

## 3. From the EER to the 23 tables

### 3.1 The mapping rules used

The EER was converted with the standard rules, and the report says which rule was applied where:

| Mapping rule |
| --- |
| Every strong entity type became a table with its own primary key. |
| Every 1:N relationship became a foreign key on the "many" side, pointing at the "one" side. |
| The weak entity became a table whose primary key is the owner's key plus its partial key. |
| The associative entity of the recursive relationship became its own table, with the pair unique. |
| The specialisation used option 8A, so the subclasses share the superclass key. |
| The `country` of an `airport`, a `hotel` and a `car` was not stored: it is reached through the `city`. |

The result is 23 tables and 30 foreign keys.

### 3.2 Where the keys came from

Every table has a single-column surrogate primary key: `country_id`, `customer_id`, `booking_item_id` and so on. The reason is practical. A surrogate key never changes, so a parent row can be corrected (a misspelled `hotel` name, a changed email) without touching its children, and a foreign key is one integer instead of a compound value.

Natural keys did not disappear; they became unique constraints, which is where they belong:

- `country`: `country_name` and `iso_code`, each unique.
- `airline`: `airline_name`.
- `airport`: `iata_code`.
- `flight`: `flight_number`.
- `scheduled_flight`: (`flight_id`, `departure_datetime`), so a route cannot be scheduled twice at the same time.
- `passport`: (`issuing_country_id`, `passport_number`), so a `passport` number is unique inside its issuing `country`.
- `visa_requirement`: (`nationality_country_id`, `destination_country_id`).
- `required_document`: (`requirement_id`, `document_name`), so a rule does not list the same document twice.
- `room_type`: (`hotel_id`, `type_name`).
- `room`: (`hotel_id`, `room_number`), so `room` 101 is unique inside its `hotel`.
- `car`: `plate_number`.
- `flight_item`: (`scheduled_flight_id`, `seat_number`) and `ticket_number`.
- `refund`: `booking_item_id`, so an item carries at most one `refund`.
- `customer`: email, which may be `NULL`, because a companion can exist without an email address.

Two composite keys are worth naming because they are not surrogates. `submitted_document` is keyed by (`application_id`, `required_document_id`) because it is a weak entity, and that composite key is the whole point of it. And `room_type` declares `UNIQUE` (`hotel_id`, `room_type_id`) purely so that `room`'s composite foreign key has a candidate key to point at: MySQL requires the referenced columns to be a key of the referenced table, and this is the smallest one that keeps the `room` in the `hotel` of its type.

### 3.3 `RESTRICT` and `CASCADE`

All 30 foreign keys keep their default action, which is `RESTRICT`, except four that cascade:

- `flight_item`, `hotel_item` and `car_item` cascade from `booking_item`. Deleting an item takes its detail row with it; a detail row without its item means nothing.
- `submitted_document` cascades from `visa_application`. Deleting an application takes the record of which documents it supplied.

Everything else restricts, and that is the safe default for this data. A `country` cannot be deleted while a `city` points at it; a scheduled `flight` cannot be deleted while a `booking` item refers to it; a `room` cannot be deleted while a stay refers to it. In a `booking` system, a delete that quietly removes a `customer`'s history is worse than an error message.

### 3.4 The constraints that live in the schema

These are the rules the database itself refuses to break.

| Constraint area | Rule |
| --- | --- |
| Statuses | Statuses are `VARCHAR` columns restricted by a named `CHECK` with a value list: `booking_item.status` is Confirmed or Cancelled; `payment.status` is Completed, Pending or Failed; `payment.method` is Cash, Credit Card, Bank Transfer or Mobile Wallet; `scheduled_flight.status` is Scheduled, Delayed, Cancelled or Completed; `car.category` is one of five values; `visa_application.status` is one of six. A typo becomes an error instead of a new status. |
| Money | Money is `DECIMAL`(10,2), never `FLOAT`, because money is not a binary fraction. Amounts that must be positive are checked: `scheduled_flight.price`, `room_type.price_per_night`, `car.daily_price` and `payment.amount` are all greater than zero, and `booking_item.price` is greater than or equal to zero. |
| Dates | Dates are ordered where the order matters: a `passport` expires after it is issued, a `flight` arrives after it departs, a stay checks out after it checks in, a rental returns after it is picked up. |
| Counts | Counts are positive: capacity, `room` capacity and `guest_count`. |
| Conditional rules | Two rules are conditional rather than simple. In `visa_requirement`, a visa type is present exactly when the visa is required. In `visa_application`, an approved application must carry a visa expiry date, and an application that is not approved must not. |

The seat is protected by `UNIQUE` (`scheduled_flight_id`, `seat_number`). Two confirmed passengers cannot hold the same seat on the same departure, and because MySQL allows several NULLs in a unique index, a cancelled item can hold no seat at all without colliding with the other cancelled items.

The `room` is protected twice. `UNIQUE` (`hotel_id`, `room_number`) makes the number unique inside its `hotel`, and the composite foreign key (`hotel_id`, `room_type_id`) to `room_type` makes it impossible to give a `room` a type that belongs to another `hotel`. Without `hotel_id` on `room`, `hotel` 3 and `hotel` 7 could both own a `room` 101 and nothing in the schema would object.

The `refund` is protected by `UNIQUE` (`booking_item_id`) and a positive amount, so a cancelled item carries one `refund`, and a `refund` cannot be zero.

### 3.5 The rules no constraint can hold

Some rules are about a set of rows, not about one row, and a `CHECK` cannot see other rows. Those became the eleven integrity checks, `Q36` to `Q46`, each written to return no rows, so a row is a rule that was broken:

- `Q36`: an international `flight` item departing from 1 December 2026 whose traveller holds no `passport` valid on 1 June 2027. This one is a warning list, not a constraint.
- `Q37`: two confirmed stays that overlap on the same `room`, treating the check-out day as free for a new check-in and ignoring cancelled items.
- `Q38`: a `refund` above the price of its item, or a `refund` on an item that is not cancelled.
- `Q39`: an item whose `service_type` does not match exactly one subclass row.
- `Q40`: a `booking` with no item at all.
- `Q41`: an application whose (`passport` `country`, destination) pair has no rule asking for a visa.
- `Q42`: a scheduled `flight` carrying more confirmed passengers than its capacity.
- `Q43`: a stay with more guests than the capacity of its `room` type.
- `Q44`: two confirmed `car` rentals that overlap on the same `car`.
- `Q45`: a submitted document that belongs to a different rule than its application's.
- `Q46`: a cancelled `flight` item that still holds a seat or a ticket number.

All eleven return no rows on the 548 rows of sample data. That is the honest claim the project can make: the data satisfies the rules, and the checks are the proof, run on demand.

### 3.6 The 23 tables at a glance

- Reference and place: `country`, `city`, `airport`, `airline`
- People and documents: `customer`, `passport`
- Visa: `visa_requirement`, `required_document`, `visa_application`, `submitted_document`
- Flights: `flight`, `scheduled_flight`
- Hotels: `hotel`, `room_type`, `room`
- Cars: `car`
- Booking: `booking`, `booking_item`, `flight_item`, `hotel_item`, `car_item`
- Money: `payment`, `refund`

The sample data holds 548 rows: 13 countries, 18 cities, 16 airports, 7 airlines, 15 routes and 27 scheduled flights, 20 customers and 23 passports, 25 visa rules with 50 required documents and 20 applications with 52 submitted documents, 10 hotels with 20 `room` types and 50 rooms, 14 cars, 26 bookings with 54 items (27 `flight` items, 20 `hotel` items, 7 `car` items), 29 payments and 5 refunds. Rows are inserted parent first, so no foreign key can fail while loading, and every query in the query script returns a meaningful result on this data.

## 4. Normalisation

### 4.1 The 3NF argument

First normal form: every cell holds one value, and there are no repeating groups. The item tables are what make that true for a `booking`. A `booking` with a `flight`, a `hotel` and a `car` is not one row with three sets of columns; it is three rows of `booking_item`, each with one service. A status is one value from a fixed list, not a sentence.

Second normal form: no non-key attribute depends on part of a composite key. The only composite primary key is `submitted_document` (`application_id`, `required_document_id`), and the only non-key attribute there is `submission_date`, which depends on the whole pair: a document is submitted for a particular application, on a date, and the date is meaningless without both. Every other table has a single-column key, so a partial dependency cannot arise.

Third normal form: no non-key attribute determines another non-key attribute. The evidence is in what the tables do not contain:

- The name of a `hotel`'s `city` is in `city`, and the name of a `city`'s `country` is in `country`. No `hotel` row repeats either of them.
- An `airline`'s name is in `airline`, and a `flight` stores `airline_id`.
- A `room` type's price and capacity are in `room_type`, and a `room` stores `room_type_id`.
- A `passport`'s issuing `country` is a foreign key, not a `country` name.
- A `booking` stores no total, so no total can disagree with the items it is the sum of.
- A `booking` stores no status, so no status can disagree with the items it is derived from.

The one deliberate exception, the item price, is argued in 4.3.

### 4.2 The `room` table: 3NF but not BCNF

The `room` table has `room_id` (primary key), `hotel_id`, `room_type_id` and `room_number`. Two facts hold:

- (`hotel_id`, `room_number`) is a candidate key, because a `room` number is unique inside its `hotel`.
- `room_type_id` determines `hotel_id`, because a `room` type belongs to one `hotel`, and `room_type_id` is not a superkey.

That second fact is a BCNF violation. It is not a 3NF violation, because `hotel_id` is part of a candidate key, and 3NF only objects when a non-key attribute determines another non-key attribute. So the table is in third normal form and not in Boyce-Codd normal form, and the report states that trade openly.

What the trade buys: `room` 101 can exist in every `hotel`, which is how hotels number rooms, and the composite foreign key keeps a `room` inside the `hotel` of its type. What it costs: one normal form.

What BCNF would cost instead: to remove `room_type_id` `hotel_id`, the table → would be split, with `hotel_id` moved into a (`room_type_id`, `hotel_id`) table, leaving `room` with `room_id`, `room_type_id` and `room_number`. The uniqueness of a `room` number inside its `hotel` would then be a property of two joined tables, so it could no longer be a unique constraint on one table; it would need a trigger, a check query, or a composite key that reintroduces the column that was removed. For a design with no triggers, that is a worse trade than the normal form it buys.

### 4.3 Why `booking_item.price` is stored

This looks like a violation of 3NF and is not. The price on the item is not a copy of the current price of the `flight`, the `room` type or the `car`. It is the price the `customer` agreed to on the day of `booking`, and it is a fact about the `booking` with its own date.

The source price changes. A scheduled `flight`'s price is per departure, a `room` type's price can be raised next month, a `car`'s daily rate can change with the season. If the item had no price of its own, every past `booking` would silently change value whenever an administrator edited a price, and the accountant's view would recompute history. Two customers who bought the same `room` in different months would show the same amount, and the amount would be the current one.

The stored price is also what makes the money report explainable months later: `Q28` compares what an item was sold for with what was paid and refunded, without ever asking the price list what the `room` costs today.

The contrast is the `booking` total. It is a sum of the items, so it is derived and not stored. The item price is not a sum of anything; it is an input.

### 4.4 Country through `city`

Country is never stored on `airport`, `hotel` or `car`. Each of them stores `city_id`, and the `city` stores `country_id`. Storing the `country` twice would mean that correcting the `country` of a `city` turns into an update of every `airport`, `hotel` and `car` in that `city`, and any row missed in that update becomes a row that disagrees with the others.

The cost is one more join whenever the `country` of a `hotel`, an `airport` or a `car` is needed: `Q14` goes from a scheduled `flight` to its arrival `airport`, to the `airport`'s `city`, to the `city`'s `country`, and groups by that `country`. The benefit is that there is exactly one place where a place's `country` is written.

### 4.5 What the design refuses to store

Nothing that can be calculated is stored. Booking totals, the number of payments on a `booking`, the number of confirmed passengers on a `flight`, the balance due and the status of a `booking` as a whole are all computed. The three views exist so that the calculation is written once and reused, rather than repeated in the application.

### 4.6 What normalisation costs

Every split table is a join. The answers the business wants are almost never in one table: `Q11` joins the `passport`, the application, the item, the scheduled `flight`, the `flight`, the `airport` and the `city` to compare a visa expiry with an arrival time. That cost is paid once per query, in a place where it can be reviewed, instead of being paid by every update that has to keep duplicated data in step.

The other cost is that the money report is not a simple sum. Items and payments are two independent one-to-many branches of a `booking`, so joining both at once multiplies rows: a `booking` with three items and two payments would count six. The accountant view builds each `SUM` in its own nested query and joins the results, which is why the three totals never multiply.

## 5. The questions most likely to be asked

| Discussion question | Answer |
| --- | --- |
| Why third normal form and not Boyce-Codd? | Because the one BCNF violation, `room_type_id` determining `hotel_id` in `room`, buys something the project needs: a `room` number unique inside its `hotel`, with the `room` kept in the `hotel` of its type by a composite foreign key. Removing it would move `hotel_id` out of `room` and make that uniqueness a property of a join, which cannot be a constraint. The table is still in third normal form, because `hotel_id` is part of a candidate key. |
| There are no triggers. What stops a double `booking`? | The seat is stopped by the database: `UNIQUE` (`scheduled_flight_id`, `seat_number`) means two confirmed passengers cannot hold the same seat on the same departure. A `room` and a `car` are not stopped at insert time. `Q19` answers "which rooms are free between these dates" before the `booking`, and `Q37` and `Q44` find an overlap after it. That is a real gap, and the honest answer is that it is covered by a procedure and a check query rather than by a constraint, because the team removed the triggers. The checks return no rows on the data, which shows the procedure was followed. |
| How is a cancellation stored? | Per item, in three statements, because there is no trigger to do it. The item's status becomes Cancelled; for a `flight` item the seat and the ticket number are cleared, which frees the seat; and a `refund` row is written against that item only when money actually goes back. Nothing is stored on the `booking`: a `booking` is cancelled when all its items are cancelled, and that is derived (`Q23`, `Q26`). `Q46` is the check that no cancelled `flight` item kept a seat. Booking 3 in the data is the example: two of its three items are cancelled, one is live, and the money view shows a negative balance of 2,850 because the `refund` was smaller than what was paid for the cancelled items. |
| Why is the price duplicated on the item? | It is not duplicated; it is a different fact. The item price is what the `customer` agreed to at `booking` time, and the price on the scheduled `flight` or the `room` type is what the service costs today. Freezing it is what stops a price change from rewriting history, and it is what lets `Q28` explain a balance months later. |
| Can a `customer` exist without a `booking`, or a `booking` without an item? | Yes to both, and the schema says so. `booking.customer_id` is `NOT NULL`, so every `booking` has a booker, but nothing requires a `customer` to have booked. `booking_item.booking_id` is `NOT NULL`, so every item belongs to a `booking`, but nothing requires a `booking` to have an item yet; `Q40` is the check that finds one that does not. |
| Is the participation in the subclass tables total? | It should be, and the database cannot enforce it. Every `booking` item should have exactly one subclass row, but SQL cannot express "exactly one of three tables". `Q39` is the check: it reports any item whose `service_type` does not match exactly one subclass row. The three subclass foreign keys cascade from `booking_item`, so the detail row cannot outlive its item. |
| Why are there two tables for flights? | Because a `flight` number is a route that repeats, and what is sold is that route on a date with a capacity and a price. Capacity, price and status change per departure, so they cannot live on the route; the route is what has a number, the dated instance is what has seats. |
| Why surrogate keys everywhere? | So a parent row can change without touching its children, and so a foreign key is one integer instead of a compound value. The natural identifiers did not disappear: they became unique constraints (IATA code, plate number, `flight` number, `passport` number inside its `country`, `room` number inside its `hotel`, seat inside its departure). |
| Where is the visa rule of an application stored? | Nowhere, and that is deliberate. An application names a `passport` and a destination; the rule that governs it is found by joining the `passport`'s issuing `country` and the destination to `visa_requirement`. There is no foreign key to `visa_requirement`, because the rule is a property of the pair, not of the application. `Q41` is the check that every application's pair has a rule asking for a visa. |
| What are the three views for? | They are the three external schemas the course asks for, and each belongs to a different user. `customer_trip_view` gives one row per `booking` item with the traveller and a Boolean visa warning. `visa_officer_view` gives the open applications with documents required, submitted and missing, and no money. `accountant_view` gives per `booking` the confirmed total, the money received, the money refunded and the balance due, and no `passport` data. The `customer` view is filtered by `booker_id` by the application, so a `customer` never sees another `customer`'s `booking`. |
| How do you know the data is consistent? | Eleven check queries, `Q36` to `Q46`, each written to return no rows, and all of them return none on the sample data. They cover the rules no constraint can hold: overlapping stays and rentals, capacity against confirmed passengers, guests against `room` capacity, refunds against item prices, cancelled items still holding a seat, items that do not match their subclass, bookings with no items, and documents submitted against another rule. |
| Why is there no invoice, no ticket table and no seat table? | Because each would hold a fact that is already held. The ticket number is an attribute of the `flight` item with a unique constraint, the seat is an attribute with a unique constraint on (scheduled `flight`, seat), and the amount owed is a calculation over the items and the payments. Each extra table would add a row to keep in step and no new question it could answer. |
| What are the limitations you would fix first? | Three. Room and `car` overlap is a procedure plus a check rather than a constraint, so a careless insert can still create one. The visa warning exists in the `customer` view, not in the `booking` process, so nothing stops a `booking` that the warning would flag. And the money columns have no currency: every amount is in one currency, which is fine for one agency and wrong for a chain. |
