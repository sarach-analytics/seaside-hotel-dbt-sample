select
    upper(trim(room_type_code))  as room_type_code,
    trim(room_type_name)         as room_type_name,
    rooms_in_type
from {{ ref('ref_room_types') }}
