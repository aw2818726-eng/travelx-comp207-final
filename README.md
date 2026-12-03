# TravelX: Integrated Travel and Reservation Management System

COMP 207 Database Systems, Faculty of Science, Ain Shams University. Final package, December 2026.

## Contents

| Path | What |
|---|---|
| `report/TravelX_Project_Report.pdf`, `.docx` | Project report |
| `presentation/TravelX_COMP207_Deck.pptx`, `.pdf` | Slide deck (26 slides) |
| `sql/travelx_full_database.sql` | Creates the 23 tables, inserts the data, creates the 3 views |
| `sql/travelx_queries.sql` | The queries, each with a comment |
| `sql/travelx_views.sql` | The 3 views on their own |
| `model/Online travel agency.mwb` | MySQL Workbench model |

## Run

Needs MySQL 8.0.16 or later.

```
mysql -u root -p < sql/travelx_full_database.sql
mysql -u root -p < sql/travelx_queries.sql
```
