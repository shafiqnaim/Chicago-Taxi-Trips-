-- Q1: Top 100 taxi IDs by total tips earned over the last N months of
-- available data. "Last 3 months" is anchored to MAX(trip_start_timestamp)
-- in the cleaned dataset, not wall-clock today, since this public dataset
-- is a historical extract rather than a live feed.

with trips as (
    select * from {{ ref('stg_taxi_trips') }}
),

ref_date as (
    select max(trip_start_timestamp) as max_ts from trips
),

recent_trips as (
    select t.*
    from trips t
    cross join ref_date r
    where t.trip_start_timestamp
        >= timestamp(datetime_sub(datetime(r.max_ts), interval {{ var('tip_earner_window_months') }} month))
),

tip_summary as (
    select
        taxi_id,
        count(*) as total_trips,
        round(sum(tips), 2) as total_tips,
        round(avg(tips), 2) as avg_tip_per_trip,
        round(sum(trip_total), 2) as total_revenue,
        round(safe_divide(sum(tips), nullif(sum(trip_total), 0)), 4) as tip_pct_of_revenue
    from recent_trips
    group by taxi_id
)

select
    taxi_id,
    total_trips,
    total_tips,
    avg_tip_per_trip,
    total_revenue,
    tip_pct_of_revenue,
    rank() over (order by total_tips desc) as tip_rank
from tip_summary
qualify tip_rank <= 100
order by tip_rank
