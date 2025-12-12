{# Loads and validates the lookup specification YAML 
   from the project root. #}
{%- macro _load_lookup_spec(spec_path) -%}
  {% set raw = load_file(spec_path) %}
  {% if raw is none %}
    {{ exceptions.raise_compiler_error("Could not load lookup-models.yml at project root") }}
  {% endif %}

  {% set spec = load_yaml(raw) %}
  {% if spec.get('sources') is none %}
    {{ exceptions.raise_compiler_error("lookup-models.yml must define `sources:`") }}
  {% endif %}

  {{ return(spec) }}
{%- endmacro %}

{# Builds the canonical lookup model name using source, 
   table, and column. #}
{%- macro _lookup_model_name(source_name, table, col) -%}
  {{ return("lkp__" ~ source_name ~ "__" ~ table ~ "__" ~ col) }}
{%- endmacro %}

{# Renders the SQL body for a single lookup model using 
   the shared macro. #}
{%- macro _render_lookup_model_body(source_name, table, col) -%}
  {% set body %}
{{ "{{ config(materialized='incremental', incremental_strategy='append') }}" }}

{{ "{{ lookup_table_sql(source('" ~ source_name ~ "', '" ~ table ~ "'), '" ~ col ~ "') }}" }}
  {% endset %}
  {{ return(body) }}
{%- endmacro %}

{# Packages a model's rendered body into the file chunk markers 
   for writing. #}
{%- macro _render_model_file_block(output_dir, source_name, table, col) -%}
  {% set model_name = _lookup_model_name(source_name, table, col) %}
  {% set path = output_dir ~ "/" ~ model_name ~ ".sql" %}
  {% set body = _render_lookup_model_body(source_name, table, col) %}
  {{ return("###FILE_BEGIN " ~ path ~ "\n" ~ body ~ "\n###FILE_END " ~ path ~ "\n") }}
{%- endmacro %}

{# Produces a schema.yml block with column tests for a single 
   lookup model. #}
{%- macro _render_schema_block(source_name, table, col) -%}
  {% set model_name = _lookup_model_name(source_name, table, col) %}
  {{ return(
"  - name: " ~ model_name ~ "\n" ~
"    columns:\n" ~
"      - name: " ~ col ~ "_id\n        tests: [not_null, unique]\n" ~
"      - name: " ~ col ~ "_raw\n        tests: [not_null, unique]\n" ~
"      - name: " ~ col ~ "\n        tests: [not_null]\n" ~
"      - name: first_seen_at\n        tests: [not_null]\n"
  ) }}
{%- endmacro %}

{# Wraps accumulated schema blocks in file markers for emission. #}
{%- macro _render_schema_file(schema_blocks, schema_yml_path) -%}
  {{ return(
    "###FILE_BEGIN " ~ schema_yml_path ~ "\n" ~
    "version: 2\n\nmodels:\n" ~ (schema_blocks | join("")) ~
    "\n###FILE_END " ~ schema_yml_path ~ "\n"
  ) }}
{%- endmacro %}

{# Orchestrates lookup model file rendering and optional 
   schema/test emission. #}
{% macro render_lookup_files(
    spec_path='lookup-models.yml',
    output_dir='models/lookups',
    emit_tests=true,
    schema_yml_path='models/lookups/schema.yml'
) -%}

  {% set spec = _load_lookup_spec(spec_path) %}
  {% set out = [] %}
  {% set schema_blocks = [] %}

  {% for s in spec.sources %}
    {% set source_name = s.source_name %}
    {% set table = s.table %}
    {% set cols = s.columns %}

    {% for c in cols %}
      {% set col = c.name %}
      {% do out.append(_render_model_file_block(output_dir, source_name, table, col)) %}

      {% if emit_tests %}
        {% do schema_blocks.append(_render_schema_block(source_name, table, col)) %}
      {% endif %}
    {% endfor %}
  {% endfor %}

  {% if emit_tests %}
    {% do out.append(_render_schema_file(schema_blocks, schema_yml_path)) %}
  {% endif %}

  {{ return(out | join("")) }}
{%- endmacro %}