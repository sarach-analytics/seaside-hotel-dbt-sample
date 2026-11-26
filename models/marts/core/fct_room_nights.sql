-- Grain: one row per booking per night stayed (one room, one night, one booking).
-- Each row carries date, channel, guest market and room type, so every slice
-- in the owner's story is a group-by on this one table.
-- Commission is deliberately not stored here: see dim_channel_commission.

select
    room_night_id,
    booking_id,
    guest_id,
    stay_date,
    night_number,
    nights_in_booking,
    booked_on,
    lead_time_days,
    room_number,
    room_type_code,
    channel_code,
    market_code,
    country_name,
    room_revenue_thb
from {{ ref('int_booking_nights') }}
{% if var('fix_split_bookings') %}
where not is_duplicate_night
{% endif %}
