{# Dispatches lookup table rendering to the adapter-specific implementation. #}
{% macro lookup_table_sql(source_relation, column_name, recode_sql=None, first_seen_col='first_seen_at') -%}
    {{ return(adapter.dispatch('lookup_table_sql', 'dbt_lookup_utils')(
            source_relation, column_name, recode_sql, first_seen_col
    )) }}
{%- endmacro %}

{# Renders the core lookup table SQL body with configurable casting and timestamp. #}
{%- macro _render_lookup_table_sql(source_relation, column_name, recode_sql, first_seen_col, id_cast_suffix, current_ts_expr) -%}
    {%- set col = column_name -%}
    {%- set col_id = col ~ '_id' -%}
    {%- set col_raw = col ~ '_raw' -%}

with source_distinct as (
        select distinct
                {{ adapter.quote(col) }} as {{ adapter.quote(col_raw) }},
                {% if recode_sql %}
                    {{ recode_sql }} as {{ adapter.quote(col) }}
                {% else %}
                    {{ adapter.quote(col) }} as {{ adapter.quote(col) }}
                {% endif %}
        from {{ source_relation }}
        where {{ adapter.quote(col) }} is not null
),

{% if is_incremental() %}
existing as (
        select {{ adapter.quote(col_raw) }}
        from {{ this }}
),
new_rows as (
        select sd.*
        from source_distinct sd
        left join existing e
            on e.{{ adapter.quote(col_raw) }} = sd.{{ adapter.quote(col_raw) }}
        where e.{{ adapter.quote(col_raw) }} is null
),
max_id as (
        select coalesce(max({{ adapter.quote(col_id) }}), 0) as max_id
        from {{ this }}
)
select
        (max_id.max_id + row_number() over (order by {{ adapter.quote(col_raw) }})){{ id_cast_suffix }}
                as {{ adapter.quote(col_id) }},
        {{ adapter.quote(col_raw) }},
        {{ adapter.quote(col) }},
        {{ current_ts_expr }} as {{ adapter.quote(first_seen_col) }}
from new_rows
cross join max_id
{% else %}
select
        (row_number() over (order by {{ adapter.quote(col_raw) }})){{ id_cast_suffix }}
                as {{ adapter.quote(col_id) }},
        {{ adapter.quote(col_raw) }},
        {{ adapter.quote(col) }},
        {{ current_ts_expr }} as {{ adapter.quote(first_seen_col) }}
from source_distinct
{% endif %}
{%- endmacro %}

{# Default adapter implementation (e.g. Postgres/Redshift) for lookup tables. #}
{% macro default__lookup_table_sql(source_relation, column_name, recode_sql=None, first_seen_col='first_seen_at') -%}
    {{ return(_render_lookup_table_sql(
        source_relation,
        column_name,
        recode_sql,
        first_seen_col,
        '::bigint',
        'current_timestamp'
    )) }}
{%- endmacro %}

{# Snowflake adapter implementation for lookup tables. #}
{% macro snowflake__lookup_table_sql(source_relation, column_name, recode_sql=None, first_seen_col='first_seen_at') -%}
    {{ return(_render_lookup_table_sql(
        source_relation,
        column_name,
        recode_sql,
        first_seen_col,
        '::number(38,0)',
        'current_timestamp()'
    )) }}
{%- endmacro %}