select
    upper(trim(channel_code))  as channel_code,
    trim(channel_name)         as channel_name,
    trim(channel_type)         as channel_type
from {{ ref('ref_channels') }}
