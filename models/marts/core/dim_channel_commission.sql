-- Commission rate history per channel. Join on
--   channel_code = ... and stay_date between valid_from and valid_to
-- to get the rate in force for a night.

select
    channel_code || '-' || strftime(valid_from, '%Y%m%d')  as channel_commission_id,
    channel_code,
    commission_rate,
    valid_from,
    valid_to
from {{ ref('stg_ref__channel_commission_rates') }}
