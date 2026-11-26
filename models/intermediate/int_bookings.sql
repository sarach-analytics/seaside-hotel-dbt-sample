-- Bookings with every messy label resolved to a code: channel spelling to
-- channel_code, country name or ISO code to guest market.

with bookings as (

    select * from {{ ref('stg_pms__bookings') }}

),

aliases as (

    select * from {{ ref('stg_ref__channel_aliases') }}

),

countries as (

    select * from {{ ref('stg_ref__country_markets') }}

)

select
    bookings.booking_id,
    bookings.guest_id,
    bookings.booked_on,
    bookings.check_in,
    bookings.check_out,
    date_diff('day', bookings.check_in, bookings.check_out)   as nights,
    date_diff('day', bookings.booked_on, bookings.check_in)   as lead_time_days,
    bookings.room_number,
    bookings.room_type_code,
    aliases.channel_code,
    countries.country_name,
    countries.market_code,
    bookings.booking_status,
    bookings.total_price_thb
from bookings
left join aliases
    on bookings.raw_channel = aliases.raw_channel
left join countries
    on bookings.raw_country = countries.raw_country
