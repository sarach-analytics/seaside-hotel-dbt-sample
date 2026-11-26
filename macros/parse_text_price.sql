{#- Prices arrive as text: "THB 12,450.00", "12450", "12,450.00", "12450.00 THB".
    Keep digits and the decimal point, then cast. -#}
{% macro parse_text_price(column) -%}
    cast(nullif(regexp_replace({{ column }}, '[^0-9.]', '', 'g'), '') as decimal(12, 2))
{%- endmacro %}
