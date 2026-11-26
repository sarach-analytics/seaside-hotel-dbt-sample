select
    market_code,
    market_name
from {{ ref('stg_ref__markets') }}
