-- The front office's night audit: room revenue posted per business date.
-- This is the number finance trusts, so the models must reconcile to it.

select
    business_date,
    rooms_occupied,
    room_revenue      as room_revenue_thb
from {{ ref('raw_night_audit') }}
