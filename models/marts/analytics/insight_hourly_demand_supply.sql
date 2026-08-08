-- Bonus insight #1: Demand/supply imbalance by hour of day.
-- trips_per_active_taxi is a proxy for how "stretched" supply is: a high
-- value means each active taxi is covering many trips, i.e. riders likely
-- face longer waits. Business value: target driver incentives (surge pay,
-- shift-start bonuses) at the specific hours where supply is thinnest
-- relative to demand, rather than blanket incentives all day.

with trips as (
    select
        taxi_id,
        trip_total,
        extract(hour from trip_start_timestamp) as pickup_hour
    from {{ ref('stg_taxi_trips') }}
)

select
    pickup_hour,
    count(*) as total_trips,
    count(distinct taxi_id) as active_taxis,
    round(safe_divide(count(*), count(distinct taxi_id)), 2) as trips_per_active_taxi,
    round(avg(trip_total), 2) as avg_fare,
    rank() over (order by safe_divide(count(*), count(distinct taxi_id)) desc) as demand_pressure_rank
from trips
group by pickup_hour
order by pickup_hour
