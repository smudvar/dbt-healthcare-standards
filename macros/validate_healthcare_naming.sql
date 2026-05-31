{#
  validate_healthcare_naming(column_name)

  Checks whether a column name follows ISO-11179 healthcare naming conventions:
    - snake_case only (lowercase letters, digits, underscores)
    - ends with an approved representation-class suffix
    - does not use banned generic suffixes (_value, _data, _info, _flag alone)
    - is not blank or excessively short

  Returns a list of violation strings. An empty list means the name is valid.

  Full reference dictionary: https://www.mdatool.com/glossary

  Usage:
    {% set issues = validate_healthcare_naming("patientbirthdate") %}
    {% if issues | length > 0 %}
      {{ log("Naming violations: " ~ issues | join(", "), info=true) }}
    {% endif %}
#}

{% macro validate_healthcare_naming(column_name) %}

  {%- set violations = [] -%}

  {# ── 1. Basic sanity ────────────────────────────────────────────── #}
  {%- if column_name is none or column_name | trim == "" -%}
    {%- do violations.append("Column name is empty") -%}
    {{ return(violations) }}
  {%- endif -%}

  {%- set name = column_name | trim | lower -%}

  {# ── 2. snake_case: only a-z, 0-9, underscore ───────────────────── #}
  {%- if not name | regex_search("^[a-z][a-z0-9_]*$") -%}
    {%- do violations.append(
      "Must be snake_case (lowercase letters, digits, underscores only, must start with a letter). Got: '" ~ column_name ~ "'"
    ) -%}
  {%- endif -%}

  {# ── 3. No double underscores ────────────────────────────────────── #}
  {%- if "__" in name -%}
    {%- do violations.append("Double underscores are not allowed: '" ~ column_name ~ "'") -%}
  {%- endif -%}

  {# ── 4. Minimum length ───────────────────────────────────────────── #}
  {%- if name | length < 4 -%}
    {%- do violations.append("Column name is too short (minimum 4 characters): '" ~ column_name ~ "'") -%}
  {%- endif -%}

  {# ── 5. Must end with an approved ISO-11179 representation suffix ── #}
  {%- set approved_suffixes = [
    "_id",   -- identifier           e.g. patient_id, claim_id, npi_id
    "_cd",   -- code                 e.g. icd10_cd, cpt_cd, ndc_cd
    "_dt",   -- date                 e.g. birth_dt, admit_dt, discharge_dt
    "_ts",   -- timestamp            e.g. created_ts, updated_ts
    "_nm",   -- name                 e.g. provider_nm, facility_nm
    "_amt",  -- monetary amount      e.g. allowed_amt, paid_amt, charge_amt
    "_qty",  -- quantity/count       e.g. days_supply_qty, units_qty
    "_cnt",  -- count                e.g. claim_line_cnt, member_cnt
    "_pct",  -- percentage/rate      e.g. copay_pct, coinsurance_pct
    "_ind",  -- indicator (boolean)  e.g. active_ind, medicare_ind
    "_txt",  -- free text            e.g. note_txt, description_txt
    "_nbr",  -- number               e.g. sequence_nbr, line_nbr
    "_yr",   -- year                 e.g. service_yr, plan_yr
    "_mo",   -- month                e.g. service_mo
    "_addr", -- address              e.g. billing_addr, mailing_addr
    "_url",  -- URL/URI              e.g. resource_url, fhir_url
    "_src",  -- source system        e.g. data_src, system_src
    "_key"   -- surrogate/natural key e.g. member_key, encounter_key
  ] -%}

  {%- set has_valid_suffix = false -%}
  {%- for suffix in approved_suffixes -%}
    {%- if name.endswith(suffix) -%}
      {%- set has_valid_suffix = true -%}
    {%- endif -%}
  {%- endfor -%}

  {%- if not has_valid_suffix -%}
    {%- do violations.append(
      "Missing ISO-11179 representation-class suffix. Approved suffixes: "
      ~ approved_suffixes | join(", ")
      ~ ". See full reference at https://www.mdatool.com/glossary"
    ) -%}
  {%- endif -%}

  {# ── 6. Banned generic terms that add no meaning ─────────────────── #}
  {%- set banned_tokens = ["_value", "_data", "_info", "_detail", "_misc", "_other"] -%}
  {%- for token in banned_tokens -%}
    {%- if token in name -%}
      {%- do violations.append(
        "Avoid generic token '" ~ token ~ "' — use a specific representation suffix instead"
      ) -%}
    {%- endif -%}
  {%- endfor -%}

  {{ return(violations) }}

{% endmacro %}


{#
  assert_healthcare_naming(models, exclude)

  Schema test wrapper: call this inside a dbt test block to assert that
  every non-excluded column in a model passes validate_healthcare_naming.

  Usage in schema.yml:
    tests:
      - dbt_healthcare_standards.assert_healthcare_naming:
          models: ref('stg_claims')
          exclude: ['_fivetran_synced', 'raw_id']
#}

{% macro assert_healthcare_naming(model, exclude=[]) %}

  {%- set columns = adapter.get_columns_in_relation(model) -%}
  {%- set failures = [] -%}

  {%- for col in columns -%}
    {%- if col.name not in exclude -%}
      {%- set issues = validate_healthcare_naming(col.name) -%}
      {%- for issue in issues -%}
        {%- do failures.append(col.name ~ ": " ~ issue) -%}
      {%- endfor -%}
    {%- endif -%}
  {%- endfor -%}

  {%- if failures | length > 0 -%}
    {{ exceptions.raise_compiler_error(
      "\n\nHealthcare naming violations found in " ~ model ~ ":\n  • "
      ~ failures | join("\n  • ")
      ~ "\n\nFull ISO-11179 reference: https://www.mdatool.com/glossary\n"
    ) }}
  {%- endif -%}

  select 1 where 1 = 0

{% endmacro %}
