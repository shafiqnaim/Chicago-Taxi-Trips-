-- For every trip, look at how much idle time preceded it for that same taxi.
-- A gap >= overwork_break_hours counts as a genuine rest break and starts a
-- new "shift"; anything shorter is treated as still on-shift (e.g. waiting
-- for the next fare).

with trips as (
    select * from {{ ref('stg_taxi_trips') }}
),

ordered as (
    select
        *,
        lag(trip_end_timestamp) over (
            partition by taxi_id order by trip_start_timestamp
        ) as prev_trip_end
    from trips
),

gapped as (
    select
        *,
        timestamp_diff(trip_start_timestamp, prev_trip_end, minute) as gap_minutes_since_prev_trip,
        case
            when prev_trip_end is null then 1
            when timestamp_diff(trip_start_timestamp, prev_trip_end, minute)
                 >= {{ var('overwork_break_hours') }} * 60 then 1
            else 0
        end as is_new_shift
    from ordered
)

select
    *,
    sum(is_new_shift) over (
        partition by taxi_id order by trip_start_timestamp
        rows between unbounded preceding and current row
    ) as shift_id
from gapped
