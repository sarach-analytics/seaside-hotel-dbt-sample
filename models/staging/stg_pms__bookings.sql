-- One row per booking line from the PMS export, typed and tidied.
-- The export sometimes holds the same booking twice after an amendment;
-- keep the copy exported last.

with source as (

    select * from {{ ref('raw_pms_bookings') }}

),

latest_copy as (

    select *
    from source
    qualify row_number() over (
        partition by trim(booking_id)
        order by cast(exported_at as timestamp) desc
    ) = 1

)

select
    trim(booking_id)                                  as booking_id,
    trim(guest_id)                                    as guest_id,
    {{ parse_messy_date('booked_on') }}               as booked_on,
    {{ parse_messy_date('check_in') }}                as check_in,
    {{ parse_messy_date('check_out') }}               as check_out,
    try_cast(nullif(trim(room_number), '') as integer) as room_number,
    upper(trim(room_type))                            as room_type_code,
    lower(trim(channel))                              as raw_channel,
    lower(trim(guest_country))                        as raw_country,
    case
        when lower(trim(status)) in ('confirmed', 'checked out') then 'confirmed'
        when lower(trim(status)) in ('cancelled', 'canceled', 'cxl') then 'cancelled'
    end                                               as booking_status,
    {{ parse_text_price('total_price') }}             as total_price_thb,
    cast(exported_at as timestamp)                    as exported_at
from latest_copy
