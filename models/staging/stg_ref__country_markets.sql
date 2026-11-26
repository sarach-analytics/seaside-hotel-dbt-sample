-- Country names and ISO codes as they appear in the export, mapped to a guest market.
select
    lower(trim(raw_country))  as raw_country,
    trim(country_name)        as country_name,
    upper(trim(market_code))  as market_code
from {{ ref('ref_country_markets') }}
