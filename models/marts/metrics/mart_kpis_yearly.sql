-- Grain: one row per hotel year (June to May). This is the owner's question
-- in one table: FY2026 against FY2025.

with months as (

    select
        dates.hotel_year,
        kpis.*
    from {{ ref('mart_kpis_monthly') }} as kpis
    inner join {{ ref('dim_date') }} as dates
        on kpis.month_start = dates.date_day

),

totals as (

    select
        hotel_year,
        count(*)                   as months,
        sum(rooms_available)       as rooms_available,
        sum(rooms_sold)            as rooms_sold,
        sum(room_revenue_thb)      as room_revenue_thb,
        sum(commission_thb)        as commission_thb,
        sum(net_room_revenue_thb)  as net_room_revenue_thb
    from months
    group by hotel_year

),

with_ratios as (

    select
        *,
        {{ hotel_kpis() }}
    from totals

)

select
    cur.*,
    {{ hotel_kpis_yoy() }}
from with_ratios as cur
left join with_ratios as ly
    on cast(substr(ly.hotel_year, 3) as integer) = cast(substr(cur.hotel_year, 3) as integer) - 1
order by cur.hotel_year
