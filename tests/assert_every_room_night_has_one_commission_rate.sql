-- Every room night must find exactly one commission rate for its channel on
-- its night. Zero means a gap in the rate history (commission silently
-- dropped); two means overlapping rows (commission charged twice).

select
    room_nights.room_night_id,
    room_nights.channel_code,
    room_nights.stay_date,
    count(rates.channel_commission_id) as rates_found
from {{ ref('fct_room_nights') }} as room_nights
left join {{ ref('dim_channel_commission') }} as rates
    on room_nights.channel_code = rates.channel_code
    and room_nights.stay_date between rates.valid_from and rates.valid_to
group by room_nights.room_night_id, room_nights.channel_code, room_nights.stay_date
having count(rates.channel_commission_id) <> 1
