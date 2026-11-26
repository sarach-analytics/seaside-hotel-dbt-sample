-- Rooms per room type per night, after rooms taken out of order for maintenance.

select
    stay_date,
    upper(trim(room_type))                 as room_type_code,
    rooms_in_type,
    rooms_out_of_order,
    rooms_in_type - rooms_out_of_order     as rooms_available
from {{ ref('raw_room_inventory') }}
