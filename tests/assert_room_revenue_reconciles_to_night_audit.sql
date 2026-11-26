-- Room revenue and rooms sold per night must match the front office's night
-- audit, the number finance signs off. Any night off by more than 1 satang fails.

with modelled as (

    select
        stay_date,
        count(*)               as rooms_sold,
        sum(room_revenue_thb)  as room_revenue_thb
    from {{ ref('fct_room_nights') }}
    group by stay_date

),

audit as (

    select business_date as stay_date, rooms_occupied, room_revenue_thb
    from {{ ref('stg_pms__night_audit') }}

)

select
    coalesce(audit.stay_date, modelled.stay_date)       as stay_date,
    audit.rooms_occupied                                as audit_rooms,
    modelled.rooms_sold                                 as modelled_rooms,
    audit.room_revenue_thb                              as audit_revenue_thb,
    modelled.room_revenue_thb                           as modelled_revenue_thb,
    coalesce(modelled.room_revenue_thb, 0)
        - coalesce(audit.room_revenue_thb, 0)           as difference_thb
from audit
full outer join modelled
    on audit.stay_date = modelled.stay_date
where abs(coalesce(modelled.room_revenue_thb, 0) - coalesce(audit.room_revenue_thb, 0)) > 0.01
   or coalesce(modelled.rooms_sold, 0) <> coalesce(audit.rooms_occupied, 0)
