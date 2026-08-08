-- Bonus insight #2: Airport pickups (O'Hare = community area 76, Midway = 56)
-- as a distinct trip segment. Business value: if these trips run
-- meaningfully higher fare/tip than the citywide average, that supports
-- steering idle drivers toward airport queues during low-demand hours, and
-- gives a concrete baseline to negotiate airport staging-lot policy with the
-- city/airport authority.

with trips as (
    select
        *,
        case
            when pickup_community_area = 76 then 'OHare'
            when pickup_community_area = 56 then 'Midway'
            else 'Other'
        end as pickup_segment
    from {{ ref('stg_taxi_trips') }}
)

select
    pickup_segment,
    count(*) as total_trips,
    round(avg(trip_total), 2) as avg_fare,
    round(avg(tips), 2) as avg_tip,
    round(avg(trip_miles), 2) as avg_miles,
    round(avg(trip_seconds) / 60.0, 1) as avg_duration_minutes,
    round(safe_divide(sum(tips), nullif(sum(trip_total), 0)), 4) as tip_pct_of_revenue
from trips
group by pickup_segment
order by total_trips desc
