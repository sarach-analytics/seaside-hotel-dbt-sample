{#- The four hotel KPIs, from summed rooms and money. One definition, used by
    every metrics mart so monthly and yearly numbers can never disagree.
      occupancy   = rooms sold / rooms available
      ADR         = room revenue / rooms sold
      RevPAR      = room revenue / rooms available
      Net RevPAR  = (room revenue - commission) / rooms available -#}
{% macro hotel_kpis() -%}
    round(rooms_sold / nullif(rooms_available, 0), 4)              as occupancy,
    round(room_revenue_thb / nullif(rooms_sold, 0), 2)             as adr_thb,
    round(room_revenue_thb / nullif(rooms_available, 0), 2)        as revpar_thb,
    round(net_room_revenue_thb / nullif(rooms_available, 0), 2)    as net_revpar_thb
{%- endmacro %}

{#- Year-over-year columns: this period against the matching prior period `ly`.
    Occupancy changes in percentage points; money KPIs change in percent. -#}
{% macro hotel_kpis_yoy() -%}
    ly.occupancy                                                   as occupancy_ly,
    ly.adr_thb                                                     as adr_ly_thb,
    ly.revpar_thb                                                  as revpar_ly_thb,
    ly.net_revpar_thb                                              as net_revpar_ly_thb,
    round((cur.occupancy - ly.occupancy) * 100, 2)                 as occupancy_yoy_pts,
    round((cur.adr_thb / nullif(ly.adr_thb, 0) - 1) * 100, 2)      as adr_yoy_pct,
    round((cur.revpar_thb / nullif(ly.revpar_thb, 0) - 1) * 100, 2) as revpar_yoy_pct,
    round((cur.net_revpar_thb / nullif(ly.net_revpar_thb, 0) - 1) * 100, 2) as net_revpar_yoy_pct
{%- endmacro %}
