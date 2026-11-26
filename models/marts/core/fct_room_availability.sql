-- Grain: one row per night per room type. The denominator for occupancy and RevPAR.

select
    strftime(stay_date, '%Y%m%d') || '-' || room_type_code  as room_availability_id,
    stay_date,
    room_type_code,
    rooms_in_type,
    rooms_out_of_order,
    rooms_available
from {{ ref('stg_pms__room_inventory') }}
