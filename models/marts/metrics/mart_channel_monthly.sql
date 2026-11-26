-- Grain: one row per month per channel.
-- Commission is looked up per night from the rate in force on that night,
-- then summed, so a mid-month rate change would still be priced correctly.

with room_nights as (

    select * from {{ ref('fct_room_nights') }}

),

rates as (

    select * from {{ ref('dim_channel_commission') }}

),

dates as (

    select date_day, month_start from {{ ref('dim_date') }}

),

priced as (

    select
        dates.month_start,
        room_nights.channel_code,
        room_nights.room_revenue_thb,
        cast(room_nights.room_revenue_thb * rates.commission_rate as decimal(14, 4)) as commission_thb
    from room_nights
    inner join dates
        on room_nights.stay_date = dates.date_day
    inner join rates
        on room_nights.channel_code = rates.channel_code
        and room_nights.stay_date between rates.valid_from and rates.valid_to

)

select
    strftime(month_start, '%Y%m') || '-' || channel_code    as channel_month_id,
    month_start,
    channel_code,
    count(*)                                                as rooms_sold,
    cast(sum(room_revenue_thb) as decimal(14, 2))           as room_revenue_thb,
    cast(round(sum(commission_thb), 2) as decimal(14, 2))   as commission_thb,
    cast(round(sum(room_revenue_thb) - sum(commission_thb), 2) as decimal(14, 2)) as net_room_revenue_thb
from priced
group by month_start, channel_code
