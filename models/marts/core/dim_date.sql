-- One row per calendar day. Covers booking dates as well as stay dates.
-- Hotel weekend = Friday and Saturday nights (the nights guests pay a premium).

with days as (

    select cast(d as date) as date_day
    from unnest(generate_series(
        timestamp '2023-06-01', timestamp '2026-12-31', interval 1 day
    )) as t(d)

)

select
    date_day,
    year(date_day)                                     as year,
    month(date_day)                                    as month,
    cast(date_trunc('month', date_day) as date)        as month_start,
    strftime(date_day, '%b %Y')                        as month_label,
    -- Hotel year runs June to May: FY2026 = Jun 2025 to May 2026.
    'FY' || cast(year(date_day + interval 7 month) as varchar) as hotel_year,
    isodow(date_day)                                   as iso_day_of_week,
    strftime(date_day, '%a')                           as day_name,
    isodow(date_day) in (5, 6)                         as is_weekend_night
from days
