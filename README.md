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
