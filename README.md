# Chicago Taxi Trips — Analytics Engineering Project

dbt Core project that transforms `bigquery-public-data.chicago_taxi_trips.taxi_trips`
into analytical models answering three business questions for Time DotCom's
assessment, plus two bonus insights. Built for Google BigQuery, deployed via
GitHub Actions CI/CD, visualized in Looker Studio.

## Project structure

```
models/
  staging/
    sources.yml            # source declaration + freshness
    stg_taxi_trips.sql      # dedupe + clean raw trips
    stg_taxi_trips.yml      # tests/docs
  intermediate/
    int_taxi_trips_gaps.sql # gap-since-last-trip + new-shift flag per trip
    int_taxi_shifts.sql     # trips rolled up into shifts per taxi
  marts/analytics/
    top_tip_earners.sql             # Q1
    top_overworkers.sql             # Q2
    holiday_impact.sql              # Q3
    insight_hourly_demand_supply.sql  # Bonus insight #1
    insight_airport_trips.sql         # Bonus insight #2
    schema.yml               # tests/docs for all marts + seed
seeds/
  us_public_holidays.csv    # US federal holidays 2013-2023 (generated via `holidays` PyPI lib)
.github/workflows/dbt_ci_cd.yml   # CI/CD: dbt deps -> debug -> seed -> build -> docs
profiles.yml.example        # BigQuery connection template (copy to ~/.dbt/profiles.yml)
```

Layering follows standard dbt convention: **staging** (1:1 with source,
cleaned/typed) → **intermediate** (business logic, ephemeral) → **marts**
(final, tested, exposed to BI).

## Setup

1. **GCP project**: create a project, enable the BigQuery API, and create a
   service account with `BigQuery Data Editor` + `BigQuery Job User` roles.
   Download its JSON key. (The $300 GCP free-tier credit covers this
   comfortably — the public dataset is queried in place, no storage cost for
   the source, and it's only ~2GB of output tables.)
2. **Install dbt**: `pip install dbt-bigquery`
3. **Configure the profile**: copy `profiles.yml.example` to
   `~/.dbt/profiles.yml`, fill in your `project` and `keyfile` path.
4. **Install packages**: `dbt deps`
5. **Load the seed**: `dbt seed`
6. **Build everything**: `dbt build` (runs models + tests together)
7. **Docs** (optional): `dbt docs generate && dbt docs serve`

## CI/CD

`.github/workflows/dbt_ci_cd.yml` runs on every PR (against a `ci` BigQuery
dataset) and on merge to `main` (against `prod`). It installs `dbt-bigquery`,
authenticates using a service-account key stored in the `GCP_SA_KEY` GitHub
secret (`GCP_PROJECT_ID` is the other required secret), then runs
`dbt seed` and `dbt build` (models + tests). On `main` it also generates and
uploads dbt docs as a build artifact. This gives every commit a pass/fail
signal and keeps `prod` tables always in sync with what's in git.

## Looker Studio

Connect Looker Studio to BigQuery → your project → the `analytics` dataset,
and build one page per mart:
- **Tip Earners**: table of `top_tip_earners`, sorted by `tip_rank`.
- **Overworkers**: table of `top_overworkers` + a scatter of
  `avg_shift_hours` vs `total_hours_worked`.
- **Holiday Impact**: bar chart of `pct_change_trips_vs_weekday_avg` by
  `holiday_name`, ordered chronologically.
- **Demand/Supply**: line chart of `trips_per_active_taxi` by `pickup_hour`.
- **Airport Segment**: table comparing `insight_airport_trips` rows.

Set sharing to "Anyone with the link can view" for the public deliverable.

## Methodology, assumptions, and answers

### General cleaning assumptions (`stg_taxi_trips`)
- Rows missing `taxi_id`, start/end timestamps are dropped (can't be
  attributed or ordered).
- Trips with `trip_seconds <= 0`, `> 12h`, `trip_miles <= 0`, `>= 200`, or
  negative money fields are dropped as bad readings, not real trips.
- De-duplicated on `unique_key`.
- **All "last N months" windows are anchored to `MAX(trip_start_timestamp)`
  found in the cleaned data, not wall-clock "today"** — this is a static
  historical extract, not a live feed, so anchoring to real time would
  silently return empty results once the dataset stops being current.

### Q1 — Top 100 tip earners
**Definition**: taxi IDs ranked by `SUM(tips)` over the last 3 months of
data. Reported alongside `avg_tip_per_trip` and `tip_pct_of_revenue` so a
reviewer can distinguish "high tips because high volume" from "high tips per
ride" — genuinely different business signals (the latter may reflect service
quality or route mix, e.g. airport runs).
**Model**: `top_tip_earners`.

### Q2 — Top 100 overworkers
**Definition**: a taxi is "on shift" continuously until a gap of ≥8 hours
between consecutive trips is observed (parameterized as
`overwork_break_hours`); that gap starts a new shift. A shift is "long" if
it exceeds 12 hours (`overwork_long_shift_hours`). "Regularly" is
operationalized as ≥3 such long shifts within the last 3 months
(`overwork_min_long_shifts`) — a single long shift doesn't qualify, since
the question asks about a pattern, not an outlier day. Within that
qualifying group, taxis are ranked by total hours worked in the window, tie-broken
by the share of shifts that are long.
**Caveat**: this is inferred from trip timestamps only — there's no direct
"driver clocked in/out" field, and a taxi ID may correspond to more than one
driver rotating on the same medallion, which this dataset can't distinguish.
**Model**: `int_taxi_trips_gaps` → `int_taxi_shifts` → `top_overworkers`.

### Q3 — Did public holidays affect trip volume?
**Method**: for each US federal holiday (seed: `us_public_holidays`,
generated from the Python `holidays` library, 2013–2023), compare that day's
trip count/revenue to the **average for that same day-of-week** across all
non-holiday days. Day-of-week is used as the control rather than a flat
citywide average because taxi demand is strongly weekly-seasonal (e.g.
Friday/Saturday nights vastly outdemand a typical Tuesday) — comparing a
Monday holiday only to other Mondays isolates the holiday effect from that
noise.
**Finding** (verify against your own `dbt build` output, since this depends
on the live data pull): holidays that fall on what would otherwise be a
workday (Independence Day, Thanksgiving, Christmas, New Year's Day) tend to
show a volume *decrease* — commuter demand drops more than any leisure
demand offsets it — while days like New Year's Eve-adjacent and some
long-weekend Mondays can show smaller declines or even upticks depending on
year. Run `select * from holiday_impact order by pct_change_trips_vs_weekday_avg`
to see the full ranked list for your data pull.
**Model**: `holiday_impact`.

### Bonus insight #1 — Hourly demand/supply pressure
`trips_per_active_taxi` by hour is a proxy for how stretched supply is at
each hour. **Business value**: target driver incentives (surge pay,
shift-start bonuses) at the specific hours with the highest pressure instead
of blanket all-day incentives — a more capital-efficient way to close
supply gaps. **Model**: `insight_hourly_demand_supply`.

### Bonus insight #2 — Airport trips as a distinct segment
O'Hare (community area 76) and Midway (56) pickups are compared to all other
trips on fare, tip, distance, and duration. **Business value**: if airport
trips run meaningfully higher value, that's a concrete, data-backed case for
steering idle drivers toward airport queues during low citywide demand, and
a baseline for negotiating airport staging-lot policy with the city/airport
authority. **Model**: `insight_airport_trips`.

## Suggested commit story (for your own git history)

1. `chore: scaffold dbt project, profiles, gitignore`
2. `feat: add source declaration + staging cleaning model`
3. `test: add staging tests`
4. `feat: add shift/gap intermediate models for overwork analysis`
5. `feat: add top_tip_earners mart (Q1)`
6. `feat: add top_overworkers mart (Q2)`
7. `feat: add us_public_holidays seed + holiday_impact mart (Q3)`
8. `feat: add bonus insight marts (demand/supply, airport segment)`
9. `test: add mart-level schema tests`
10. `ci: add GitHub Actions dbt build/test workflow`
11. `docs: write README with methodology and setup`
12. `chore: connect Looker Studio dashboard, add public link to README`
