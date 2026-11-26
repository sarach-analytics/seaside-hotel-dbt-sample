-- Every spelling of a channel name seen in the export, mapped to one code.
select
    lower(trim(raw_channel))   as raw_channel,
    upper(trim(channel_code))  as channel_code
from {{ ref('ref_channel_aliases') }}
