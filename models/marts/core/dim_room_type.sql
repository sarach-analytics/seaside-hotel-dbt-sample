select
    room_type_code,
    room_type_name,
    rooms_in_type
from {{ ref('stg_ref__room_types') }}
