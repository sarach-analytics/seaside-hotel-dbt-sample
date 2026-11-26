-- Explode each confirmed booking into one row per night stayed.
-- Revenue is split evenly across nights; the last night takes the rounding
-- remainder so the nights always add back to the booking total.
--
-- is_duplicate_night flags the split-booking bug: a stay extension keyed as
-- a new booking_id that repeats the last night of the original stay in the
-- same room. One room can only be sold once per night, so the night belongs
-- to the booking made first; the later copy is the duplicate.

with bookings as (

    select * from {{ ref('int_bookings') }}
    where booking_status = 'confirmed'

),

nights as (

    select
        bookings.*,
        cast(stay_ts as date) as stay_date
    from bookings,
        unnest(generate_series(
            cast(bookings.check_in as timestamp),
            cast(bookings.check_out as timestamp) - interval 1 day,
            interval 1 day
        )) as t(stay_ts)

),

numbered as (

    select
        *,
        row_number() over (partition by booking_id order by stay_date) as night_number,
        -- exact integer satang, rounded half up: the same on every platform
        cast(cast((cast(total_price_thb * 100 as bigint) + nights // 2) // nights
                  as decimal(18, 0)) * 0.01 as decimal(12, 2))             as even_share_thb
    from nights

)

select
    booking_id || '-' || strftime(stay_date, '%Y%m%d')     as room_night_id,
    booking_id,
    guest_id,
    stay_date,
    night_number,
    nights                                                 as nights_in_booking,
    booked_on,
    lead_time_days,
    room_number,
    room_type_code,
    channel_code,
    country_name,
    market_code,
    cast(case
        when night_number = nights
            then total_price_thb - even_share_thb * (nights - 1)
        else even_share_thb
    end as decimal(12, 2))                                 as room_revenue_thb,
    row_number() over (
        partition by room_number, stay_date
        order by booked_on, booking_id
    ) > 1                                                  as is_duplicate_night
from numbered
