{#- Use the folder's schema name as-is (raw, staging, intermediate, marts)
    instead of dbt's default "main_staging" style prefix. -#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}{{ target.schema }}{%- else -%}{{ custom_schema_name | trim }}{%- endif -%}
{%- endmacro %}
