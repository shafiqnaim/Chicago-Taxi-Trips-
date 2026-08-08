-- Q3: Did US public holidays move trip volume/revenue?
-- Method: for each holiday, compare that day's trip count and revenue to the
-- AVERAGE for that same day-of-week across all non-holiday days in the
-- dataset. Day-of-week is the control because taxi demand is strongly
-- weekly-seasonal (Fri/Sat nights vs. Tue mornings), so comparing a Monday
-- holiday only to other Mondays isolates the holiday effect.

with daily as (
    select
        date(trip_start_timestamp) as trip_date,
        count(*) as trip_count,
        round(sum(trip_total), 2) as total_revenue
    from {{ ref('stg_taxi_trips') }}
    group by trip_date
),

holidays as (
    select holiday_date, holiday_name from {{ ref('us_public_holidays') }}
),

labeled as (
    select
        d.trip_date,
        d.trip_count,
        d.total_revenue,
        h.holiday_name,
        h.holiday_date is not null as is_holiday,
        extract(dayofweek from d.trip_date) as day_of_week
    from daily d
    left join holidays h on d.trip_date = h.holiday_date
),

baseline as (
    select
        day_of_week,
        avg(trip_count) as avg_trip_count_dow,
        avg(total_revenue) as avg_revenue_dow
    from labeled
    where not is_holiday
    group by day_of_week
)

select
    l.trip_date,
    l.holiday_name,
    l.day_of_week,
    l.trip_count,
    l.total_revenue,
    round(b.avg_trip_count_dow, 1) as avg_trip_count_same_weekday,
    round(b.avg_revenue_dow, 2) as avg_revenue_same_weekday,
    round(safe_divide(l.trip_count - b.avg_trip_count_dow, b.avg_trip_count_dow), 3) as pct_change_trips_vs_weekday_avg,
    round(safe_divide(l.total_revenue - b.avg_revenue_dow, b.avg_revenue_dow), 3) as pct_change_revenue_vs_weekday_avg
from labeled l
join baseline b using (day_of_week)
where l.is_holiday
order by l.trip_date
