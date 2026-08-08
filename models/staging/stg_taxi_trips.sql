-- Cleans the raw public dataset:
--   * drops rows with missing keys/timestamps
--   * drops physically impossible trips (zero/negative distance or duration,
--     duration > 12h treated as a bad reading rather than one real trip,
--     negative money fields)
--   * de-duplicates on unique_key, keeping the first-seen record

{{
    config(
        materialized='incremental',
        unique_key='unique_key',
        partition_by={
            "field": "_loaded_at_date",
            "data_type": "date",
            "granularity": "day"
        },
        on_schema_change='sync_all_columns'
    )
}}

with source as (
    select * from {{ source('chicago_taxi_trips', 'taxi_trips') }}
),

deduped as (
    select *
    from source
    qualify row_number() over (partition by unique_key order by trip_start_timestamp) = 1
),

cleaned as (
    select
        unique_key,
        taxi_id,
        cast(trip_start_timestamp as timestamp) as trip_start_timestamp,
        cast(trip_end_timestamp as timestamp)   as trip_end_timestamp,
        trip_seconds,
        trip_miles,
        pickup_community_area,
        dropoff_community_area,
        coalesce(fare, 0)   as fare,
        coalesce(tips, 0)   as tips,
        coalesce(tolls, 0)  as tolls,
        coalesce(extras, 0) as extras,
        coalesce(trip_total, fare + coalesce(tips,0) + coalesce(tolls,0) + coalesce(extras,0)) as trip_total,
        payment_type,
        company,
        pickup_latitude,
        pickup_longitude,
        dropoff_latitude,
        dropoff_longitude,
        current_timestamp() as _loaded_at,
        current_date()      as _loaded_at_date
    from deduped
    where
        taxi_id is not null
        and trip_start_timestamp is not null
        and trip_end_timestamp is not null
        and trip_end_timestamp > trip_start_timestamp
        and trip_seconds is not null
        and trip_seconds > 0
        and trip_seconds <= 43200          -- 12h cap: treat longer "trips" as bad readings
        and trip_miles is not null
        and trip_miles > 0
        and trip_miles < 200               -- drop implausible outliers for a single Chicago trip
        and fare >= 0
        and coalesce(tips, 0) >= 0
        and coalesce(trip_total, 0) >= 0
)

select * from cleaned
