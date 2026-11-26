{#- The PMS export mixes three date formats. Try each; anything else stays null
    so a not_null test fails loudly instead of guessing.
    dd/mm/yyyy is read day-first: the hotel's PMS is set to Thai locale. -#}
{% macro parse_messy_date(column) -%}
    cast(coalesce(
        try_strptime(trim({{ column }}), '%Y-%m-%d'),
        try_strptime(trim({{ column }}), '%d/%m/%Y'),
        try_strptime(trim({{ column }}), '%d %b %Y')
    ) as date)
{%- endmacro %}
