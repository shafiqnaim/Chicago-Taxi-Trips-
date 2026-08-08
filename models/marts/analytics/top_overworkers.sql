-- Q2: Top 100 "overworkers" - taxi IDs that (a) log more total hours worked
-- than others and (b) regularly run long shifts (> overwork_long_shift_hours)
-- without an 8h+ break in between, over the last N months of data.
-- "Regularly" is operationalized as at least overwork_min_long_shifts such
-- shifts within the window, so a single one-off long shift doesn't qualify.

with shifts as (
    select * from {{ ref('int_taxi_shifts') }}
),

ref_date as (
    select max(shift_end) as max_ts from shifts
),

recent_shifts as (
    select s.*
    from shifts s
    cross join ref_date r
    where s.shift_end
        >= timestamp(datetime_sub(datetime(r.max_ts), interval {{ var('overwork_window_months') }} month))
),

taxi_summary as (
    select
        taxi_id,
        count(*) as total_shifts,
        countif(shift_hours > {{ var('overwork_long_shift_hours') }}) as long_shift_count,
        round(safe_divide(
            countif(shift_hours > {{ var('overwork_long_shift_hours') }}), count(*)
        ), 3) as pct_long_shifts,
        round(avg(shift_hours), 2) as avg_shift_hours,
        round(max(shift_hours), 2) as max_shift_hours,
        round(sum(shift_hours), 2) as total_hours_worked
    from recent_shifts
    group by taxi_id
),

qualifying as (
    -- must regularly (not just once) work long shifts without adequate rest
    select *
    from taxi_summary
    where long_shift_count >= {{ var('overwork_min_long_shifts') }}
)

select
    taxi_id,
    total_shifts,
    long_shift_count,
    pct_long_shifts,
    avg_shift_hours,
    max_shift_hours,
    total_hours_worked,
    rank() over (order by total_hours_worked desc, pct_long_shifts desc) as overwork_rank
from qualifying
qualify overwork_rank <= 100
order by overwork_rank
