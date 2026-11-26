select
    upper(trim(market_code))  as market_code,
    trim(market_name)         as market_name
from {{ ref('ref_markets') }}
