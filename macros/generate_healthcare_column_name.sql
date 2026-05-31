{#
  generate_healthcare_column_name(entity, property, representation)

  Generates an ISO-11179-compliant snake_case column name from its three
  semantic components:

    entity          - the object class (what the data is about)
                      e.g. "patient", "claim", "provider", "member"
    property        - the characteristic being measured or described
                      e.g. "date of birth", "total charge", "npi number"
    representation  - the format/class of the value
                      e.g. "dt", "amt", "id", "cd", "nm", "ind"

  Returns a string: entity_property_representation

  Full reference: https://www.mdatool.com/glossary

  Examples:
    {{ generate_healthcare_column_name("patient", "date of birth", "dt") }}
    → patient_date_of_birth_dt

    {{ generate_healthcare_column_name("claim", "total charge", "amt") }}
    → claim_total_charge_amt

    {{ generate_healthcare_column_name("provider", "npi", "id") }}
    → provider_npi_id
#}

{% macro generate_healthcare_column_name(entity, property, representation) %}

  {%- set approved_representations = {
    "id":   "Identifier — a unique key for the entity (e.g. patient_id, npi_id)",
    "cd":   "Code — a coded classification value (e.g. icd10_cd, cpt_cd, ndc_cd)",
    "dt":   "Date — a calendar date with no time component (e.g. admit_dt, birth_dt)",
    "ts":   "Timestamp — a date + time value (e.g. created_ts, updated_ts)",
    "nm":   "Name — a human-readable label (e.g. provider_nm, facility_nm)",
    "amt":  "Amount — a monetary value in USD (e.g. paid_amt, allowed_amt)",
    "qty":  "Quantity — a count or measured quantity (e.g. days_supply_qty)",
    "cnt":  "Count — an aggregated integer count (e.g. claim_line_cnt)",
    "pct":  "Percentage — a rate or ratio (e.g. copay_pct, coinsurance_pct)",
    "ind":  "Indicator — a boolean true/false flag (e.g. active_ind, medicare_ind)",
    "txt":  "Text — free-form descriptive text (e.g. note_txt, auth_reason_txt)",
    "nbr":  "Number — a non-identifier numeric value (e.g. sequence_nbr, line_nbr)",
    "yr":   "Year — a 4-digit calendar year (e.g. service_yr, plan_yr)",
    "mo":   "Month — a 2-digit calendar month (e.g. service_mo)",
    "addr": "Address — a postal or physical address string (e.g. billing_addr)",
    "url":  "URL — a web URI or FHIR endpoint (e.g. resource_url)",
    "src":  "Source — the originating system identifier (e.g. data_src)",
    "key":  "Key — a surrogate or composite key (e.g. member_key, encounter_key)"
  } -%}

  {# Validate representation class #}
  {%- if representation not in approved_representations -%}
    {{ exceptions.raise_compiler_error(
      "Unknown representation class '" ~ representation ~ "'.\n"
      ~ "Approved classes:\n"
      ~ approved_representations.keys() | list | join(", ")
      ~ "\nSee full reference at https://www.mdatool.com/glossary"
    ) }}
  {%- endif -%}

  {# Sanitize each component to snake_case tokens #}
  {%- set clean_entity   = entity   | trim | lower | replace(" ", "_") | replace("-", "_") -%}
  {%- set clean_property = property | trim | lower | replace(" ", "_") | replace("-", "_") -%}
  {%- set clean_rep      = representation | trim | lower -%}

  {%- set column_name = clean_entity ~ "_" ~ clean_property ~ "_" ~ clean_rep -%}

  {{ return(column_name) }}

{% endmacro %}


{#
  healthcare_column_ref(entity, property, representation)

  Convenience alias — identical to generate_healthcare_column_name but reads
  more naturally inside select statements.

  Usage:
    select
      {{ healthcare_column_ref("patient", "birth", "dt") }}          as patient_birth_dt,
      {{ healthcare_column_ref("claim",   "allowed charge", "amt") }} as claim_allowed_charge_amt
    from source('raw', 'claims')
#}

{% macro healthcare_column_ref(entity, property, representation) %}
  {{ return(generate_healthcare_column_name(entity, property, representation)) }}
{% endmacro %}


{#
  generate_healthcare_model_stub(entity, columns)

  Generates a minimal dbt model SELECT stub with ISO-11179-compliant aliases
  for a list of (source_col, entity, property, representation) tuples.

  Usage:
    {{ generate_healthcare_model_stub("claim", [
      ("clm_id",        "claim",    "id",           "id"),
      ("member_id",     "member",   "id",           "id"),
      ("admit_date",    "claim",    "admit",        "dt"),
      ("total_charge",  "claim",    "total_charge", "amt"),
      ("icd_code",      "diagnosis","primary",      "cd")
    ]) }}
#}

{% macro generate_healthcare_model_stub(entity, columns) %}

select
  {%- for source_col, col_entity, col_property, col_rep in columns %}
  {{ source_col }} as {{ generate_healthcare_column_name(col_entity, col_property, col_rep) }}
  {%- if not loop.last %},{% endif %}
  {%- endfor %}

from {{ "{{" }} source('raw', '{{ entity }}') {{ "}}" }}

{% endmacro %}
