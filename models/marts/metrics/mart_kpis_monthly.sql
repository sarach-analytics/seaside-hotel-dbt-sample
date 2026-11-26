-- Grain: one row per month. Occupancy, ADR, RevPAR and Net RevPAR, each with
-- the same month last year. The first 12 months have no prior year, so their
-- year-over-year columns are null.

with sold as (

    select
        month_start,
        sum(rooms_sold)            as rooms_sold,
        sum(room_revenue_thb)      as room_revenue_thb,
        sum(commission_thb)        as commission_thb,
        sum(net_room_revenue_thb)  as net_room_revenue_thb
    from {{ ref('mart_channel_monthly') }}
    group by month_start

),

available as (

    select
        dates.month_start,
        sum(availability.rooms_available)  as rooms_available
    from {{ ref('fct_room_availability') }} as availability
    inner join {{ ref('dim_date') }} as dates
        on availability.stay_date = dates.date_day
    group by dates.month_start

),

kpis as (

    select
        available.month_start,
        available.rooms_available,
        coalesce(sold.rooms_sold, 0)                as rooms_sold,
        coalesce(sold.room_revenue_thb, 0)          as room_revenue_thb,
        coalesce(sold.commission_thb, 0)            as commission_thb,
        coalesce(sold.net_room_revenue_thb, 0)      as net_room_revenue_thb
    from available
    left join sold
        on available.month_start = sold.month_start

),

with_ratios as (

    select
        *,
        {{ hotel_kpis() }}
    from kpis

)

select
    cur.*,
    {{ hotel_kpis_yoy() }}
from with_ratios as cur
left join with_ratios as ly
    on ly.month_start = cur.month_start - interval 1 year
order by cur.month_start
