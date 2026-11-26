-- A night cannot sell more rooms than it has. Sum the room nights across
-- every channel first, then compare with the rooms available that night,
-- for the hotel as a whole and for each room type.
-- (Not "no night has more than 30 rooms": out-of-order rooms lower the cap.)

with sold as (

    select stay_date, room_type_code, count(*) as rooms_sold
    from {{ ref('fct_room_nights') }}
    group by stay_date, room_type_code

),

available as (

    select stay_date, room_type_code, rooms_available
    from {{ ref('fct_room_availability') }}

),

by_room_type as (

    select
        available.stay_date,
        available.room_type_code,
        coalesce(sold.rooms_sold, 0)  as rooms_sold,
        available.rooms_available
    from available
    left join sold
        on available.stay_date = sold.stay_date
        and available.room_type_code = sold.room_type_code

),

hotel as (

    select
        stay_date,
        'ALL'                 as room_type_code,
        sum(rooms_sold)       as rooms_sold,
        sum(rooms_available)  as rooms_available
    from by_room_type
    group by stay_date

),

-- Room nights on a date or room type with no inventory row at all.
orphans as (

    select sold.stay_date, sold.room_type_code, sold.rooms_sold, 0 as rooms_available
    from sold
    left join available
        on sold.stay_date = available.stay_date
        and sold.room_type_code = available.room_type_code
    where available.stay_date is null

)

select * from by_room_type where rooms_sold > rooms_available
union all
select * from hotel where rooms_sold > rooms_available
union all
select * from orphans
