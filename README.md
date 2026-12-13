# Chicago Taxi Coverage: a dbt and BigQuery warehouse with a Power BI layer

A small data warehouse built with dbt on BigQuery, versioned in Git, with a two-page Power BI report on top. It asks one question about Chicago's taxis: **which neighbourhoods are underserved by taxis, and do drivers earn less in those areas?** The warehouse is the main work: a raw extract, a staging layer that applies nine cleaning rules, a star schema, summary tables for reporting and 47 automated tests. The dashboard is there to show the marts answer a real question.

**Tools:** BigQuery (sandbox) · dbt platform (Studio IDE, seeds, tests, production job) · Git and GitHub (branches and pull requests) · Power BI Desktop (Import mode, DAX, Shape map, field parameter, HTML Content visual) · Claude (Anthropic) as an AI collaborator throughout
**Data:** City of Chicago taxi trips, BigQuery public dataset `bigquery-public-data.chicago_taxi_trips.taxi_trips`, 2019 and 2023 · ACS 2019 to 2023 population by community area
**Last updated:** December 2026

> **Illustrative audience.** The report is written for Chicago's taxi regulator (the Department of Business Affairs and Consumer Protection). That role is my framing for a portfolio project; I have no connection to the department. The trip data is real public data, and it ends in December 2023.

---

## Contents

1. [Headline findings](#1-headline-findings)
2. [How AI was used in this project](#2-how-ai-was-used-in-this-project)
3. [Architecture](#3-architecture)
4. [Dashboard preview](#4-dashboard-preview)
5. [The question, and what changed](#5-the-question-and-what-changed)
6. [Data, profiling and cleaning](#6-data-profiling-and-cleaning)
7. [The dbt project](#7-the-dbt-project)
8. [Definitions](#8-definitions)
9. [Power BI model](#9-power-bi-model)
10. [Design decisions](#10-design-decisions)
11. [Validation](#11-validation)
12. [Limitations](#12-limitations)
13. [Questions this raises for the regulator](#13-questions-this-raises-for-the-regulator)
14. [Challenges and what went wrong](#14-challenges-and-what-went-wrong)
15. [Repository structure and how to reproduce](#15-repository-structure-and-how-to-reproduce)
16. [Appendix A: SQL](#appendix-a-sql)
17. [Appendix B: DAX](#appendix-b-dax)

---

## 1. Headline findings

All figures compare the same eight months of 2019 and 2023 (January to June, August, September), as an average per valid day.

- **Taxi pickups fell by 61%.** Chicago taxis made 45,944 pickups a day in 2019 and 17,956 in 2023. Active taxis fell less, from 5,447 to 3,226 (−41%), so each remaining taxi made 5.6 pickups a day instead of 8.4.
- **Downtown lost the most, the airport the least.** The Loop lost 76% of its pickups and Near North Side 71%. O'Hare lost only 17%, and its share of all pickups doubled, from 9.4% to 20.1%.
- **Per resident, taxi service is thin almost everywhere.** Pickups per 1,000 residents per day fell from 16.0 to 6.5 city-wide. In 2023, 32 of the 77 community areas had fewer than 1 pickup per 1,000 residents a day. Gage Park was the lowest at 0.09.
- **The rise in 41 areas is probably not better service.** 41 areas had more pickups per resident in 2023 than in 2019, mostly on the South Side and from very low levels (Englewood went from 0.6 to 2.1). But together they gained about 578 pickups a day, while better recording alone moved about 636 pickups a day from "unknown" into named areas: trips with no recorded pickup area fell from 7.7% to 4.2%. The rise fits inside what the recording change could produce.
- **Trips got longer and pricier, with no change in meter rates.** The average fare rose from $14.43 to $22.28 (+54%), and the average trip from 14.7 to 20.4 minutes. Chicago's meter rates did not change between 2016 and 2023, so the rise comes from longer trips, partly the larger airport share (an O'Hare trip averaged $39.49 in 2023).
- **Underserved areas pay drivers only a little less on the meter.** In 2023, the 32 least served areas paid $60.14 per hour with a passenger, 8% below the city-wide $65.53; the 7 best-served areas paid $65.81. Across the 77 areas, coverage and fare per hour are only weakly related (correlation 0.24 with coverage on a log scale). Whatever keeps taxis away from these areas is mostly not visible on the meter. The likely cost, the empty drive to reach them and back, is not in the data.

---

## 2. How AI was used in this project



I used Claude (Anthropic) through a Claude Project, as on my four dashboards. This project was different: I wanted to learn data warehousing, dbt and Git, and I was a complete beginner in dbt and Git. So Claude's main role was teacher and guide.

**What Claude did.** Claude suggested combining dbt, Git and a warehouse in one project. It explained data warehousing, dbt and Git before we started, and gave me a short Git warm-up. It wrote most of the profiling queries, the extract query and the dbt models, and explained every new idea before using it (seeds, sources, `ref()`, materializations, tests, fingerprint keys). It found and repaired the damaged boundaries CSV and cleaned the company name file from my template. In Power BI it was connected to the open model through the Power BI modeling tools: it wrote the DAX measures, tested them with query-only measures before I approved them, and built both report pages by writing the report definition files. The 12 HTML measures that draw the headers, tiles and takeaways were written by Claude. At the end it reviewed the whole project as a critic, including this README.

**What I did.** I chose the Chicago taxi data and the comparison period, and made every cleaning decision from the profiling results (nine rules in section 6). I set up the Google Cloud service account, the dbt platform account, the GitHub repository and the production environment. I wrote the YAML test files myself, which is where most of my mistakes were (section 14), and I ran every query and every dbt command and read the results back. Every change to the dbt project reached `main` through a branch and a pull request that I opened and merged. In Power BI I built the relationships, simplified the community area boundaries in mapshaper and set up the Shape map and the field parameter. I asked for the redesign when the first layout looked like a copy of my tactical dashboard, and I chose the layout, the palette and every chart option.

**How the work was controlled.** Early on, a first batch of measures went into the model before I had read them. They were correct and stayed, but from then on I applied the rule from my tactical dashboard: every DAX measure is shown to me in full and approved before it goes into the model. Every number was checked against a separate BigQuery query, and I ran those checks myself (section 11).

**The SQL stayed at my level.** The models use CTEs, `CASE`, `COUNTIF`, `SELECT DISTINCT` and ordinary joins. Where something new appeared, such as `FARM_FINGERPRINT` or dbt's Jinja `ref()`, it was explained first.

---

## 3. Architecture

```
bigquery-public-data.chicago_taxi_trips.taxi_trips   (212M trips, 2013 to 2023, not partitioned)
        │  one-off CREATE TABLE AS SELECT, run by hand  (setup/01_extract_raw_trips.sql)
        ▼
chicago_taxi_raw.taxi_trips_2019_2023                (29.2M rows, 15 columns, 3.62 GB)   ── dbt source
        │
        ▼  dbt (staging: view)
stg_trips                                            dedup, matched months, broken days out, two flags
        │
        ▼  dbt (marts: tables)                        + seeds: community areas, population, company names
fct_trips · dim_community_area · dim_company · dim_date
        │
        ▼  dbt (reporting tables)
agg_trips_area_hour · agg_taxis_area_year · agg_taxis_year
        │  dataset `analytics`, built by the dbt production job
        ▼
Power BI (Import): Coverage page · Economics page
```

Power BI never reads the raw table or the 15-million-row fact table. It imports a summary of trips, fares, seconds and tips per date, hour and pickup area (503,430 rows), and builds every ratio in DAX from those sums.

---

## 4. Dashboard preview

| Page | Question it answers |
|---|---|
| **Coverage** | Which neighbourhoods get the fewest taxi pickups per resident, and how did that change since 2019? |
| **Economics** | Do trips in underserved areas pay drivers less? |

<!-- Jan: add the two page screenshots here. -->
[Coverage page]
<img width="1920" height="1080" alt="Chicago taxi trips Coverage Page" src="https://github.com/user-attachments/assets/2df18e3c-2d78-445f-bed3-c381f24fce30" />
[Economics page]
<img width="1920" height="1080" alt="Chicago taxi trips Economics Page" src="https://github.com/user-attachments/assets/64a3f425-6f18-41c0-b090-ecb46e81de7b" />

A PDF of the pages is in [Chicago taxi trips.pdf](https://github.com/user-attachments/files/36291511/Chicago.taxi.trips.pdf)

**Coverage.** A header with the question and a one-line answer, four tiles (pickups per day, pickups per 1,000 residents, active taxis, share of the three busiest areas), pickups by hour of day for 2019 and 2023, a table of areas sorted least served first, and a map of the 77 community areas. A dropdown switches the map between coverage in 2023 and the change since 2019. The map is shaded by rank, so each of the 77 areas has its own shade, and hovering shows the real values. Clicking an area filters the hour chart and the table; the tiles always show all of Chicago.

**Economics.** A header with the question and the answer, four tiles (fare per trip, minutes per trip, fare per hour with a passenger, tip rate), a scatter of all 77 areas with coverage across (log scale) and fare per hour up, fare per hour by hour of day, and a table of areas sorted by lowest fare per hour, where the tip rate is left blank for areas with fewer than 30 card or mobile trips. Clicking a dot filters the hour chart and the table.

Both pages end with a "What this means" box. Every number in the headers, tiles and takeaways comes from a measure, so the text cannot drift from the data.

---

## 5. The question, and what changed

> *Which Chicago neighbourhoods are underserved by taxis, and how do trip economics differ in those areas?*

1. **Coverage.** Pickups per community area, absolute and per 1,000 residents, in 2019 and 2023.
2. **Economics.** Fare per trip, trip length and fare per hour with a passenger, by area and hour.
3. **The link.** Do the least served areas also pay drivers less?

What changed along the way:

1. **The period.** I planned a continuous 2019 to 2023 trend. Profiling showed the public copy is missing almost everything from October 2019 to May 2022, so the low 2021 total is a data gap, not a market collapse. I switched to a fair two-year comparison: the same calendar months in 2019 (before COVID) and 2023 (the latest full year).
2. **The unit of comparison.** Because six broken days had to be removed, the years are compared as averages per valid day (239 in each year), not as totals.
3. **The extract.** I expected a date filter to make queries on the public table cheap. It is not partitioned, so every query reads all 212 million rows. I made one copy of 2019 to 2023 instead and pointed everything at that.
4. **The design.** The first layout borrowed heavily from my tactical dashboard and looked like a copy. I rebuilt it around a large map on Coverage and a wide scatter on Economics, with a new indigo palette.

---

## 6. Data, profiling and cleaning

### Sources

| Source | What it gives |
|---|---|
| `bigquery-public-data.chicago_taxi_trips.taxi_trips` | One row per taxi trip: start time (rounded to 15 minutes), duration, distance, pickup and dropoff community area, fare, tips, payment type, company, taxi ID |
| Chicago Data Portal, *Boundaries – Community Areas* | The 77 community area numbers and names (seed), and the shapes for the map |
| Chicago Data Portal, *ACS 5 Year Data by Community Area* | Population per community area, ACS 2019 to 2023 estimate (seed). Total 2,647,621 |

### The raw extract

A one-off `CREATE TABLE AS SELECT` (`setup/01_extract_raw_trips.sql`), run by hand in the BigQuery console, not by dbt, so it can never be rebuilt by accident. It copies every trip from 2019 to 2023, 29,228,209 rows, with 15 of the 23 columns. The long text IDs are replaced by `FARM_FINGERPRINT` integers (8-byte hashes), which keeps the table at 3.62 GB instead of an estimated 8 to 9 GB, inside the sandbox's 10 GB limit. Duplicates, distinct counts and joins still work on the integers.

### What profiling showed

| Check | Result |
|---|---|
| Months present | 42 of 60. Missing entirely: November 2019 and April 2020 to August 2021. Near-empty or implausibly low: several months in 2019, 2021 and 2022. Continuous from June 2022 |
| Duplicates | 4,350,424 extra rows, mostly January to May 2019 and February 2020. Every duplicated trip appears exactly twice and the copies are identical in all 15 columns |
| Broken days | Six days with 4% to 48% of a normal day and no holiday, five of them the last day of a quarter: 2019-06-29, 2019-06-30, 2019-09-30, 2023-03-31, 2023-06-30, 2023-09-30 |
| Missing pickup area | 7.7% of trips in 2019, 4.2% in 2023 |
| Extreme values | Trips up to 24 hours, 1,429 miles and $9,999 |
| Zero-mile trips | 14.5% (2019) and 10.6% (2023). Most have a normal duration and fare: real short trips with no distance recorded |
| Tips | Recorded on card and mobile payments only. Cash fell from 49% of trips to 30%, so tips per trip would rise even if nobody tipped differently |
| Company names | 68 raw names; the same company is often written two ways (case, punctuation, legal suffix), usually one way per year |
| `trip_total` | Includes an unexplained fixed $0.50 on 27% to 31% of trips. Not used |
| Timezone | Pickups are lowest at 03:00 and peak at 17:00, so the timestamps are Chicago local time. No conversion |

### Cleaning rules

Rules R1 to R3 remove rows; the rest add columns. Every trip that survives R1 to R3 counts as a pickup.

| # | Rule | Why |
|---|---|---|
| R1 | Keep one row per trip (`SELECT DISTINCT`) | 4.35M exact duplicates |
| R2 | Keep 2019 and 2023, months January to June, August and September | The only months present and complete in both years |
| R3 | Drop the six broken days | Partial loads. Leaves 239 valid days in each year |
| R4 | Flag `is_valid_for_economics`: false when the fare is missing or 0, the duration is missing, 0 or over 4 hours, the fare is over $250, the distance is over 100 miles, or the payment type is No Charge or Dispute | The pickup happened, but the meter values cannot be trusted. Economics measures use valid trips only (2.4% invalid in both years) |
| R5 | Zero-mile trips with a duration stay valid | They look like real short trips (about 9 minutes, normal fares) |
| R6 | Zero-mile, zero-second trips count as pickups but fall out of economics through R4 | Possibly some non-trips; the same 1.9% in both years |
| R7 | Flag `is_tip_measurable`: card and mobile payments | Cash tips are not recorded |
| R8 | Clean company names through the seed `company_mapping.csv` (68 raw names to 59 companies) | Same company, different spellings |
| R9 | Missing pickup area becomes area 0, "UNKNOWN AREA" | Keeps city totals complete. Area 0 has no population, so it is left out of per-resident measures and area rankings |

After R1 to R3: **10,980,680 trips in 2019 and 4,291,532 in 2023, over 239 days each.**

---

## 7. The dbt project

Built on the dbt platform (Fusion engine, "v2 Stable") in the browser Studio IDE, with no command line. dbt connects to BigQuery through a service account with three roles (BigQuery Job User, Data Editor, Read Session User); the key is stored in dbt, never in the repository.

### Models

| Layer | Model | Materialization | Rows | What it does |
|---|---|---|---|---|
| Source | `chicago_taxi_raw.taxi_trips_2019_2023` | (raw table) | 29,228,209 | The one-off extract, declared as a dbt source |
| Seeds | `community_areas`, `community_population`, `company_mapping` | tables | 77 / 77 / 68 | Reference data loaded from CSV |
| Staging | `stg_trips` | view | 15,272,212 | Rules R1 to R7: dedup, period, broken days, renamed columns, the two flags |
| Marts | `fct_trips` | table | 15,272,212 | One row per trip; cleaned company (R8), area 0 for missing areas (R9), pickup hour |
| | `dim_community_area` | table | 78 | 77 areas with population, plus the unknown member 0 |
| | `dim_company` | table | 59 | Cleaned company names and type |
| | `dim_date` | table | 478 | One row per valid day, built from the dates in `fct_trips`. Not a continuous calendar |
| Reporting | `agg_trips_area_hour` | table | 503,430 | Trips, valid trips, fare, seconds and tips per date, hour and pickup area. What Power BI imports |
| | `agg_taxis_area_year` | table | 156 | Distinct taxis per area and year |
| | `agg_taxis_year` | table | 2 | Distinct taxis per year, city-wide |

Staging is a view to save storage: it holds no data, only the query. The marts are tables, because Power BI and the tests read them many times. The summary tables hold sums, not averages, so every ratio can be rebuilt correctly at any level. Distinct taxis cannot be summed across areas, which is why the city total has its own table.

`dim_company` and the company column in `fct_trips` are built and tested but not used by the dashboard. They are there for a company-level analysis I did not get to.

### Tests

47 tests run on every `dbt build`:

| Where | Tests |
|---|---|
| Source | `trip_key` and `trip_start_timestamp` not null (2) |
| Seeds | Unique and not-null keys, population not null, every population name exists in the areas file, company type in an accepted list (12) |
| `stg_trips` | `trip_key` unique and not null; year is 2019 or 2023; pickup area exists in the areas seed; every raw company name exists in the mapping; both flags not null (7) |
| Marts | Unique and not-null keys on all dimensions; every foreign key in `fct_trips` and the summary tables exists in its dimension; accepted values for years and company types (25) |
| Singular | `assert_agg_trips_match_fct`: trips and valid trips per year in the summary table equal `fct_trips` (1) |

The population seed has no area numbers, only names, so it is joined to the areas by name. The tests guard that join: names are unique in both files, so no area can get two populations, and every population name must exist in the areas file, so no population row is lost. That all 77 areas got a population was checked by row count (77 and 77) and the city total (2,647,621).

### Git workflow

Every change to the dbt project reached `main` through a feature branch and a pull request:

| PR | Branch | What it added |
|---|---|---|
| #1 | `setup/init-project` | Project skeleton, example models removed |
| #2 | `feature/seeds` | The three seeds and their tests |
| #3 | `feature/staging` | Raw source, extract script, `stg_trips` and its tests |
| #4 | `feature/marts` | Fact and dimension tables and their tests |
| #5 | `feature/reporting` | `dim_date`, the three summary tables and the reconciliation test |
| #6 | `feature/validations` | Validation queries, DAX export, README and `.gitignore` rules for Power BI |

The Power BI project files were uploaded at the end through GitHub's website, straight to `main`.

### Production

A dbt environment "Production" builds from `main` into the BigQuery dataset `analytics`; development work goes to a personal dataset. The job "Production build" runs `dbt build` (seeds, models and tests together) and generates the docs. It has no schedule, because the data ends in 2023; I run it by hand after a merge. A run reads about 25 to 30 GB, mostly the tests on the staging view, which re-run the deduplication over the raw table. Power BI reads only from `analytics`.

---

## 8. Definitions

| Term | Definition |
|---|---|
| **Matched months** | January to June, August and September, in both 2019 and 2023 |
| **Valid day** | A day in the matched months that is not one of the six broken days. 239 in each year |
| **Pickup** | Any trip that survives the dedup and the period rules, whatever its meter values |
| **Pickups per day** | Pickups ÷ valid days |
| **Pickups per 1,000 residents per day** | Pickups per day in an area ÷ its population × 1,000. Trips with no recorded area are left out |
| **Least served areas** | Areas with fewer than 1 pickup per 1,000 residents a day in 2023 (32 areas) |
| **Coverage rank** | The area's place among the 77, from 1 (fewest pickups per 1,000 residents in 2023, or the largest fall since 2019) to 77. Used only to colour the map |
| **Active taxis** | Distinct taxis with at least one pickup in the matched months of that year, in that area or city-wide |
| **Valid trip** | A trip with `is_valid_for_economics` true (rule R4) |
| **Fare per trip** | Metered fare of valid trips ÷ valid trips. Tips, tolls and extras are not included |
| **Minutes per trip** | Trip seconds of valid trips ÷ valid trips ÷ 60 |
| **Fare per hour with a passenger** | Metered fare of valid trips ÷ their trip seconds × 3,600. The measure is named `Earnings per hour` in the model |
| **Tip rate** | Tips ÷ fare, on valid card and mobile trips only |
| **Top 3 area share** | Share of all pickups made in the three busiest areas of 2023: Near North Side, O'Hare and the Loop |
| **pp** | Percentage points: the difference between two percentages |

All money is in dollars of the year, not adjusted for inflation.

---

## 9. Power BI model

Import mode from the `analytics` dataset. A star schema with three relationships, all one-to-many, single direction and active:

```
dim_date  1 ──── * agg_trips_area_hour * ──── 1  dim_community_area  1 ──── *  agg_taxis_area_year
```

| Table | Rows | Role |
|---|---|---|
| `agg_trips_area_hour` | 503,430 | Trips, fares, seconds and tips per date, hour and area |
| `dim_date` | 478 | Valid days. `Valid days` counts its rows, so it is the denominator of every per-day measure. Not marked as a date table, because it skips days |
| `dim_community_area` | 78 | Area names and population, plus area 0 |
| `agg_taxis_area_year` | 156 | Distinct taxis per area and year |
| `agg_taxis_year` | 2 | City-wide distinct taxis; not related, read directly by the active taxis measures |
| `Map metric` | 2 | Field parameter that switches the map between the two rank measures: coverage in 2023 and the change since 2019 |
| `Measures Table` | | All 49 measures |

Auto-detected relationships were turned off; Power BI's guesses joined the wrong columns.

**Measures** (49, each with a description in the model; full code in [`powerbi/dax/chicago_taxi_measures.dax`](powerbi/dax/chicago_taxi_measures.dax))

| Folder | Count | What is in it |
|---|---|---|
| Coverage | 20 | Pickups, valid days, per day, per 1,000 residents, active taxis, each for 2019 and 2023 with the change; top 3 share, unknown area share, areas with higher coverage; two ranks for the map |
| Economics | 17 | Fare per trip, minutes per trip, fare per hour, tip rate, each for 2019 and 2023 with the change; the tip rate for the area table, blank below 30 trips |
| HTML | 12 | Headers, eight tiles and two takeaway boxes |

The map is a Shape map. Its shapes are the community area boundaries from the Chicago Data Portal, converted to TopoJSON and simplified to 9.4% of the original detail in mapshaper.org so the file loads quickly. The shapes are matched to the data by area name.

---

## 10. Design decisions

| Decision | Reasoning |
|---|---|
| A one-off extract outside dbt | The public table is not partitioned. One copy costs about 56 GB of query once; every later query reads the 3.62 GB copy instead of 212M rows |
| Fingerprint IDs | Keeps the extract inside the sandbox's 10 GB of storage without losing any ability to count or join |
| Two years, matched months, per valid day | The only fair comparison the data allows |
| Missing area kept as area 0 | City totals stay complete and match everything else; per-resident measures leave it out |
| Summary table for Power BI, ratios in DAX | 503K rows instead of 15M. Storing sums, not averages, means fare per trip or fare per hour can be rebuilt correctly for any area, hour or year |
| A separate table for city-wide active taxis | A taxi working in ten areas would be counted ten times if area counts were added up |
| Pickups per 1,000 residents next to raw pickups | Raw pickups would rank downtown and the airports first and say little about residents. Per resident, a small area with few trips shows up as underserved |
| Rank, not value, on the map | On a value scale O'Hare's 221.8 pickups per 1,000 residents pushed 72 of the 77 areas into the darkest tenth of the colours, and one area's +453% did the same to the change view. Ranks give every area its own shade (1 = least served, or largest fall); the tooltip keeps the real values |
| Tip rate blank below 30 trips in the area table | Riverdale's 0.0% came from a single card trip. Seven areas fall below 30 card or mobile trips in 2023 |
| Log scale on the scatter | Coverage runs from 0.09 to 222 pickups per 1,000 residents. On a linear axis, 70 of the 77 areas were squeezed into the left 5% of the chart |
| Tiles and headers always city-wide | Clicking an area should explore the detail, not rewrite the headline numbers |
| Fare and minutes pills in grey; fare per hour and tip rate in red or green | A higher fare is good for drivers and bad for riders, and longer trips are mostly the airport mix. Fare per hour and tips matter to drivers, so they get a direction |
| Indigo palette, layout different from my tactical dashboard | Same IBCS rules (2023 in blue, 2019 in grey, red and green only for changes, pills always carry words), but a look of its own |

---

## 11. Validation

Every calculation measure was checked against a separate BigQuery query, with the expected value written down before the check ran. The queries are in [`analyses/validation_queries.sql`](analyses/validation_queries.sql), each with its expected result.

**Warehouse**

| Check | Expected | Observed |
|---|---|---|
| Extract rows | 29,228,209 (sum of the yearly counts) | 29,228,209 |
| `stg_trips` rows = distinct `trip_key` | 10,980,680 and 4,291,532 | Same |
| Valid days per year | 239 and 239 | Same |
| Trips not valid for economics | 2019 between 223,973 and 270,955; 2023 between 85,419 and 103,553 (from the profiling counts) | 261,476 and 100,949 |
| Tip-measurable trips | 5,420,413 and 2,384,392 (card + mobile counts) | Same, exactly |
| Summary table = fact table (dbt test) | Trips and valid trips per year equal | Equal |
| Production `analytics` = development dataset | Same row counts | Same |
| All 47 dbt tests | Pass | Pass |

**Power BI measures** (all of Chicago unless stated)

| Measure | BigQuery | Power BI |
|---|---|---|
| Pickups per day 2019 / 2023 | 45,944.3 / 17,956.2 | 45,944.3 / 17,956.2 |
| Pickups per 1,000 residents 2019 / 2023 | 16.01 / 6.50 | 16.01 / 6.50 |
| Active taxis 2019 / 2023 | 5,447 / 3,226 | 5,447 / 3,226 |
| Loop: per 1,000 residents, active taxis 2023 | 316.2 → 75.9 (−76.0%), 2,914 | Same |
| Fare per trip 2019 / 2023 | $14.43 / $22.28 | Same |
| Minutes per trip | 14.7 / 20.4 | Same |
| Fare per hour with a passenger | $58.93 / $65.53 | Same |
| Tip rate | 22.42% / 21.87% | Same |
| Top 3 area share 2019 / 2023 | 64.5% / 57.9% | Same |
| Unknown area share 2019 / 2023 | 7.7% / 4.2% | Same |
| Least served areas, fare per hour 2023 | 32 areas, $60.14 | 32 areas, $60.14 |
| Most served areas (10+ per 1,000), fare per hour 2023 | 7 areas, $65.81 | Same |

**Final checks in the model**

- All 49 measures have a description and none is in an error state.
- Both rank measures give 77 distinct ranks and are blank for area 0; Gage Park ranks 1 for coverage and the Loop 1 for change.
- Total trips in the model, 15,272,212, equal 10,980,680 + 4,291,532.
- The hour chart's 24 hours add up exactly to the city's pickups per day (45,944.3 and 17,956.2), so no trips fall outside an hour.
- The 12 HTML measures were read against the numbers above, and their colours were checked against the theme.

**Things that look odd but are explained**

- **Riverdale's tip rate was 0.0%.** Only one of its 3,334 valid trips in 2023 was paid by card or app, and that one had no tip. Seven areas have fewer than 30 tip-measurable trips in 2023, so the area table leaves their tip rate blank.
- **Burnside pays $95 an hour and Riverdale's coverage rose 453%.** Both are small numbers of trips (1,313 and 3,334 valid trips in 2023) and should not be read as patterns.
- **McKinley Park has very short trips (9.8 minutes, $11.30).** 18% of its 2023 trips were not valid for economics, against 2% city-wide. Something unusual is recorded there, and the data does not say what.
- **The top 3 share fell.** O'Hare's share doubled, but the Loop and Near North Side fell so far that the three together have a smaller share than in 2019.

---

## 12. Limitations

- **Taxis only.** Uber, Lyft and other ride-hail trips are a separate dataset. "Underserved by taxis" does not mean "no rides". In outer neighbourhoods ride-hail probably carries most trips.
- **Two years, eight months each.** The public copy is missing most of October 2019 to May 2022, so there is no trend between the two years, and July, October, November and December are missing from both.
- **Better recording inflates 2023 per area.** Trips without a pickup area fell from 7.7% to 4.2%, so some trips that were "unknown" in 2019 are counted in an area in 2023. The gain in the 41 rising areas is about that size.
- **One population for both years.** The ACS 2019 to 2023 estimate is used for 2019 and 2023. Community area figures are estimates, because census tracts and community areas do not line up exactly.
- **Fare per hour is not driver earnings.** Only time with a passenger is recorded. Empty driving, waiting and the drive back are not, so real hourly earnings are lower. The gap may be largest in exactly the areas this report calls underserved, where a driver is less likely to find the next passenger nearby.
- **Tips are card and mobile only,** and in several far South Side areas almost no trips were paid that way; the area table blanks the tip rate below 30 such trips.
- **Small areas are noisy.** Areas with a few hundred or a few thousand trips a year can show extreme fares or changes.
- **The map shows order, not distance.** Ranks make every area visible but hide how far apart areas are: rank 76 (the Loop, 75.9) and rank 77 (O'Hare, 221.8) look as close as ranks 1 and 2. The tooltip and the table carry the real values.
- **Money is not adjusted for inflation.** Prices rose between 2019 and 2023, so the 11% rise in fare per hour is smaller in real terms. Chicago also charged a per-trip fuel surcharge at times; I did not check whether it falls in these months or is included in the `fare` column.
- **Pickup areas only.** Coverage is measured where trips start. Dropoff areas are in `fct_trips` but not analysed.
- **Association, not causation.**
- **The sandbox expires tables after 60 days.** The raw extract expires on 10 February 2027; a rebuild after that needs the extract run again.

---

## 13. Questions this raises for the regulator

The data cannot answer these. They are what I would look at next.

1. **Do ride-hail trips fill the gap?** Joining the city's rideshare dataset by community area would show whether the 32 least served areas are underserved overall or only by taxis.
2. **How long is the empty drive?** Taxi IDs and timestamps could estimate the gap between one dropoff and the next pickup by area. That is where the real cost of serving outer areas would show.
3. **Why do so few trips in some South Side areas use cards?** Riverdale, Pullman and Burnside have almost no card or app payments. Is that cash, a prepaid program, or a recording issue?
4. **What happened in McKinley Park?** Very short trips and many invalid ones suggest something like a base or a recording practice, not normal service.
5. **Which companies serve the least served areas?** `dim_company` is already in the warehouse for this.

---

## 14. Challenges and what went wrong

- **The partitioning mistake.** Claude first told me that filtering to 2019 to 2023 would roughly halve the cost of each query. The public table is not partitioned, so a date filter saves nothing; I checked `INFORMATION_SCHEMA` and we switched to the one-off extract.
- **The data was not what it seemed.** The low 2021 total looked like COVID; it was missing months. A month with double the trips was duplicates. Five of six suspicious days were the last day of a quarter. Each of these changed the plan before any model was built.
- **A damaged CSV.** I opened the community areas export in Excel and saved it again. Excel split the long boundary shapes across lines and switched numbers to Polish formatting. All 77 area numbers and names were recovered from the text.
- **dbt setup.** My development credentials did not save the first time, my seeds ended up in the project root instead of `seeds/`, and after one merge the Studio still showed the old `main` until I pulled from remote.
- **YAML.** Most of my errors: indentation, `-name` without a space, `version: 1` instead of `2`, wrong accepted values, a test on the wrong column, and a three-space indent that broke a whole file. I learned to read the error as "line X, column Y" against "collection started at line A, column B".
- **A test that passed without running.** A singular test showed green, but zero tests had run, because the file did not exist where dbt looked. Now I check how many tests ran, not only the colour.
- **Power BI guessed relationships.** It joined the wrong columns on import. I deleted them, turned auto-detect off and built the three myself.
- **A dashboard that looked like a copy.** The first Coverage page reused the layout of my tactical dashboard almost exactly. I rebuilt it around a larger map, with a different grid, an hour chart and a new palette.
- **Building pages as files.** Claude built the pages by writing Power BI's report files, so every round meant save, close, write, reopen. Some settings were ignored when written by hand: the scatter's log scale had to be switched on in Power BI.
- **No `PROPER` in DAX.** The takeaways capitalise area names ("Gage Park" from "GAGE PARK") with a few lines of `UPPER`, `LOWER` and `MID`, because DAX has no proper-case function.

---

## 15. Repository structure and how to reproduce

```
.
├── README.md
├── dbt_project.yml                         # project name, staging = view, marts = table
├── .gitignore
├── setup/
│   └── 01_extract_raw_trips.sql            # one-off extract, run by hand in BigQuery
├── seeds/
│   ├── community_areas.csv                 # 77 areas
│   ├── community_population.csv            # ACS 2019 to 2023 population
│   ├── company_mapping.csv                 # 68 raw company names to 59
│   └── _seeds.yml                          # seed descriptions and tests
├── models/
│   ├── staging/
│   │   ├── _sources.yml                    # the raw table as a dbt source
│   │   ├── stg_trips.sql
│   │   └── stg_trips.yml
│   └── marts/
│       ├── fct_trips.sql
│       ├── dim_community_area.sql
│       ├── dim_company.sql
│       ├── dim_date.sql
│       ├── agg_trips_area_hour.sql
│       ├── agg_taxis_area_year.sql
│       ├── agg_taxis_year.sql
│       └── marts.yml                       # descriptions and tests for all marts
├── tests/
│   └── assert_agg_trips_match_fct.sql      # summary table reconciles with the fact table
├── analyses/
│   └── validation_queries.sql              # BigQuery checks of the dashboard numbers
├── Chicago taxi trips.pbip                 # Power BI project: open this
├── Chicago taxi trips.Report/              # report pages and visuals; the theme and map shapes are in StaticResources/
├── Chicago taxi trips.SemanticModel/       # model: tables, relationships, measures
└── powerbi/
    └── dax/
        └── chicago_taxi_measures.dax       # all 49 measures with descriptions
```

Everything below runs in a browser and Power BI Desktop, with no command line.

1. **BigQuery.** In a Google Cloud project (the free sandbox is enough), create a dataset `chicago_taxi_raw` with location **US**. In `setup/01_extract_raw_trips.sql`, replace `lucky-wonder-509711-c4` with your project ID and run it once. It reads about 56 GB and should return 29,228,209 rows.
2. **Service account.** Create a service account with the roles BigQuery Job User, BigQuery Data Editor and BigQuery Read Session User, and download a JSON key. Keep the key out of the repository.
3. **dbt.** Fork this repository. On the dbt platform, create a project with a BigQuery connection (service account JSON, location US) and connect it to your fork. In `models/staging/_sources.yml`, change `database:` to your project ID.
4. **Build.** In the Studio, run `dbt build`. It loads the seeds, builds the models and runs all 47 tests; about 25 to 30 GB of query.
5. **Production.** Create a production environment that writes to a dataset called `analytics`, and a job that runs `dbt build`. Run it once.
6. **Validate.** Paste the queries from `analyses/validation_queries.sql` into the BigQuery console, with your project ID. Each one states the result to expect.
7. **Power BI.** Open `Chicago taxi trips.pbip` in Power BI Desktop. The headers, tiles and takeaways need the **HTML Content** custom visual from AppSource; add it through "Get more visuals" if asked. In Power Query, change the BigQuery project in the source step of each table to yours, then refresh. Compare with section 11: 45,944.3 and 17,956.2 pickups a day.

**Credit.** Taxi trips: City of Chicago, published as a BigQuery public dataset. Community areas and population: Chicago Data Portal. Meter rates: City of Chicago BACP, [taximeter fare notice effective 1 January 2016](https://chicago.gov/content/dam/city/depts/bacp/publicvehicleinfo/taxiindustrynotices/15-120NEWTAXIMETERFAREANDPLACARD12292015.pdf); [WBBM News](https://www.audacy.com/wbbm780/news/local/chicago-taxi-fare) later reported the next proposed increase as drivers' first since 2016.

---

## Appendix A: SQL

- [`setup/01_extract_raw_trips.sql`](setup/01_extract_raw_trips.sql): the one-off raw extract
- [`models/staging/stg_trips.sql`](models/staging/stg_trips.sql): rules R1 to R7
- [`models/marts/`](models/marts/): the fact, dimension and summary tables
- [`tests/assert_agg_trips_match_fct.sql`](tests/assert_agg_trips_match_fct.sql): the reconciliation test
- [`analyses/validation_queries.sql`](analyses/validation_queries.sql): ten checks of the dashboard numbers, each with its expected result

The staging model, the heart of the cleaning:

```sql
WITH deduplicated AS (
	SELECT DISTINCT
		trip_key,
		taxi_key,
		trip_start_timestamp,
		trip_seconds,
		trip_miles,
		pickup_community_area,
		dropoff_community_area,
		fare,
		tips,
		payment_type,
		company
		FROM {{ source('chicago_taxi_raw', 'taxi_trips_2019_2023') }}
		WHERE EXTRACT(YEAR FROM trip_start_timestamp) IN (2019, 2023)
			AND EXTRACT(MONTH FROM trip_start_timestamp) IN (1, 2, 3, 4, 5, 6, 8, 9)
			AND DATE(trip_start_timestamp) NOT IN (DATE '2019-06-29', DATE '2019-06-30', DATE '2019-09-30', DATE '2023-03-31', DATE '2023-06-30', DATE '2023-09-30')
)
SELECT
	trip_key,
	taxi_key,
	trip_start_timestamp,
	DATE(trip_start_timestamp) AS trip_date,
	EXTRACT(YEAR FROM trip_start_timestamp) AS trip_year,
	trip_seconds,
	trip_miles,
	pickup_community_area AS pickup_area_number,
	dropoff_community_area AS dropoff_area_number,
	fare,
	tips,
	payment_type,
	company AS company_raw,
	CASE
		WHEN fare IS NULL OR fare = 0 THEN FALSE
		WHEN trip_seconds IS NULL OR trip_seconds = 0 OR trip_seconds > 14400 THEN FALSE
		WHEN fare > 250 THEN FALSE
		WHEN trip_miles > 100 THEN FALSE
		WHEN payment_type IN ('No Charge', 'Dispute') THEN FALSE
		ELSE TRUE
	END AS is_valid_for_economics,
	payment_type IN ('Credit Card', 'Mobile') AS is_tip_measurable
	FROM deduplicated
```

---

## Appendix B: DAX

All 49 measures with their descriptions are in [`powerbi/dax/chicago_taxi_measures.dax`](powerbi/dax/chicago_taxi_measures.dax). The core logic:

<details>
<summary>Per day and per resident</summary>

```dax
// dim_date holds only valid days, so counting its rows gives the right denominator for any filter.
Valid days = COUNTROWS ( dim_date )

Trips per day = DIVIDE ( [Trips], [Valid days] )

// Area 0 (no recorded pickup area) has no population, so it is left out of the numerator too.
Trips per 1,000 residents per day 2023 =
VAR TripsPerDay =
    CALCULATE (
        [Trips per day],
        dim_date[year_number] = 2023,
        KEEPFILTERS ( dim_community_area[area_number] <> 0 )
    )
RETURN
    DIVIDE ( TripsPerDay, [Population] ) * 1000
```

</details>

<details>
<summary>Distinct taxis, which cannot be added up</summary>

```dax
// One area: its own count. No area filter: the city-wide table. Several areas: blank,
// because a taxi that worked in two of them would be counted twice.
Active taxis 2023 =
VAR AreaTaxis =
    CALCULATE ( SUM ( agg_taxis_area_year[active_taxis] ), agg_taxis_area_year[trip_year] = 2023 )
VAR CityTaxis =
    CALCULATE ( SUM ( agg_taxis_year[active_taxis] ), agg_taxis_year[trip_year] = 2023 )
RETURN
    SWITCH (
        TRUE (),
        HASONEVALUE ( dim_community_area[area_number] ), AreaTaxis,
        NOT ISFILTERED ( dim_community_area ), CityTaxis,
        BLANK ()
    )
```

</details>

<details>
<summary>Ratios of sums, never averages of averages</summary>

```dax
Fare per trip =
DIVIDE ( SUM ( agg_trips_area_hour[valid_fare] ), SUM ( agg_trips_area_hour[valid_trips] ) )

// Named Earnings per hour in the model; shown as "Fare per hour with a passenger".
Earnings per hour =
DIVIDE ( SUM ( agg_trips_area_hour[valid_fare] ), SUM ( agg_trips_area_hour[valid_seconds] ) ) * 3600

Tip rate =
DIVIDE ( SUM ( agg_trips_area_hour[tip_amount] ), SUM ( agg_trips_area_hour[tip_trip_fare] ) )
```

</details>

<details>
<summary>Share of the three busiest areas</summary>

```dax
// The three busiest areas of 2023, used for both years so the comparison is like for like.
Top 3 area share 2019 =
CALCULATE (
    VAR Top3 =
        TOPN ( 3, FILTER ( VALUES ( dim_community_area[area_number] ), dim_community_area[area_number] <> 0 ), [Trips per day 2023] )
    RETURN
        DIVIDE ( CALCULATE ( [Trips per day 2019], Top3 ), [Trips per day 2019] ),
    REMOVEFILTERS ( dim_community_area )
)
```

</details>

---

## Author

**Jan Pruszczyński**, Warsaw · [LinkedIn](https://www.linkedin.com/in/jan-pruszczynski) · [GitHub](https://github.com/JanPruszczynski)
