-- Commission is a contract term of the channel, not a property of a booking.
-- Each row is in force from valid_from until the day before the next row.

select
    upper(trim(channel_code))  as channel_code,
    commission_rate,
    valid_from,
    coalesce(
        lead(valid_from) over (partition by upper(trim(channel_code)) order by valid_from)
            - interval 1 day,
        date '9999-12-31'
    )::date                    as valid_to
from {{ ref('ref_channel_commission_rates') }}
