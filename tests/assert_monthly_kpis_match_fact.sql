-- Monthly ADR, RevPAR and occupancy in mart_kpis_monthly must equal the same
-- figures computed straight from the facts: summed room revenue over summed
-- room nights sold (fct_room_nights) and summed rooms available
-- (fct_room_availability). Any month off by more than 1 satang (or 0.0001 of
-- occupancy) fails.
--
-- This pins the rule that a multi-day ratio is SUM / SUM. An average of the
-- nightly ADRs would weight a quiet night the same as a full one and give a
-- different number, and this test would catch it.

with sold as (

    select
        dates.month_start,
        count(*)                       as rooms_sold,
        sum(nights.room_revenue_thb)   as room_revenue_thb
    from {{ ref('fct_room_nights') }} as nights
    inner join {{ ref('dim_date') }} as dates
        on nights.stay_date = dates.date_day
    group by dates.month_start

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

fact as (

    select
        available.month_start,
        round(coalesce(sold.room_revenue_thb, 0) / nullif(sold.rooms_sold, 0), 2)    as adr_thb,
        round(coalesce(sold.room_revenue_thb, 0) / nullif(available.rooms_available, 0), 2)
                                                                                   as revpar_thb,
        round(coalesce(sold.rooms_sold, 0) / nullif(available.rooms_available, 0), 4) as occupancy
    from available
    left join sold
        on available.month_start = sold.month_start

)

select
    coalesce(mart.month_start, fact.month_start)  as month_start,
    mart.adr_thb                                  as mart_adr_thb,
    fact.adr_thb                                  as fact_adr_thb,
    mart.revpar_thb                               as mart_revpar_thb,
    fact.revpar_thb                               as fact_revpar_thb,
    mart.occupancy                                as mart_occupancy,
    fact.occupancy                                as fact_occupancy
from {{ ref('mart_kpis_monthly') }} as mart
full outer join fact
    on mart.month_start = fact.month_start
where mart.month_start is null
   or fact.month_start is null
   or abs(coalesce(mart.adr_thb, 0) - coalesce(fact.adr_thb, 0)) > 0.01
   or (mart.adr_thb is null) <> (fact.adr_thb is null)
   or abs(coalesce(mart.revpar_thb, 0) - coalesce(fact.revpar_thb, 0)) > 0.01
   or abs(coalesce(mart.occupancy, 0) - coalesce(fact.occupancy, 0)) > 0.0001
