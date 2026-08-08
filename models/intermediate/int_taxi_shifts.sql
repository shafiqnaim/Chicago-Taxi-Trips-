-- Collapses trips into shifts: a continuous run of driving for one taxi
-- with no break of overwork_break_hours or longer in between.

with trip_gaps as (
    select * from {{ ref('int_taxi_trips_gaps') }}
),

shifts as (
    select
        taxi_id,
        shift_id,
        min(trip_start_timestamp) as shift_start,
        max(trip_end_timestamp)   as shift_end,
        timestamp_diff(max(trip_end_timestamp), min(trip_start_timestamp), minute) / 60.0 as shift_hours,
        count(*) as trips_in_shift,
        round(sum(trip_total), 2) as shift_revenue
    from trip_gaps
    group by taxi_id, shift_id
)

select * from shifts
