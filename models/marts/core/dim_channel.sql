-- One row per booking channel. The commission rate is NOT here: it changes
-- over time, so it lives in dim_channel_commission with valid-from dates.

select
    channel_code,
    channel_name,
    channel_type,
    channel_type = 'OTA'  as is_ota
from {{ ref('stg_ref__channels') }}
