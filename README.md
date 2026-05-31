# dbt-healthcare-standards

A dbt package that enforces **ISO-11179 naming conventions** for healthcare data pipelines — so every column name in your Snowflake, Databricks, or BigQuery warehouse means the same thing to every team.

Full reference dictionary: **[mdatool.com/glossary](https://www.mdatool.com/glossary)** — 100,000+ standardized healthcare terms, abbreviations, and naming conventions, free.

---

## Why column naming matters in healthcare data

Healthcare data pipelines fail in quiet ways. A column called `date` could be an admit date, discharge date, or date of birth. A column called `amount` could be billed, allowed, or paid. These ambiguities cause production bugs, incorrect risk scores, and audit failures.

ISO-11179 solves this by requiring every column name to encode three things:

```
entity  +  property  +  representation_class

patient_birth_dt        →  patient  +  birth  +  dt (date)
claim_allowed_amt       →  claim    +  allowed  +  amt (monetary amount)
provider_npi_id         →  provider +  npi     +  id (identifier)
rendering_provider_npi_id  →  full entity path  +  npi  +  id
```

When every engineer follows this standard, you can read a SELECT list and immediately know what every column is, what type it holds, and what entity it belongs to — without opening documentation.

This package brings that standard directly into your dbt project as macros and tests.

---

## Installation

Add to your `packages.yml`:

```yaml
packages:
  - git: "https://github.com/mdatool/dbt-healthcare-standards"
    revision: main
```

Then run:

```bash
dbt deps
```

Requires **dbt >= 1.3.0**.

---

## Macros

### `validate_healthcare_naming(column_name)`

Returns a list of violation strings for a given column name. An empty list means the name is valid.

```sql
{% set issues = validate_healthcare_naming("patientbirthdate") %}
-- returns: ["Must be snake_case...", "Missing ISO-11179 representation-class suffix..."]

{% set issues = validate_healthcare_naming("patient_birth_dt") %}
-- returns: []  ✓ valid
```

**What it checks:**
- snake_case format (lowercase, underscores, no spaces or camelCase)
- Starts with a letter
- No double underscores
- Minimum length of 4 characters
- Ends with an [approved representation suffix](#representation-class-suffixes)
- No banned generic tokens (`_value`, `_data`, `_info`, `_detail`)

---

### `assert_healthcare_naming(model, exclude=[])`

Use as a dbt schema test to assert that all columns in a model are compliant. Raises a compiler error listing every violation if any column fails.

```yaml
# models/schema.yml
models:
  - name: stg_claims
    tests:
      - dbt_healthcare_standards.assert_healthcare_naming:
          exclude: ['_fivetran_synced', '_loaded_at']
```

---

### `generate_healthcare_column_name(entity, property, representation)`

Generates a compliant column name from its three semantic parts.

```sql
-- In a macro or model:
{{ generate_healthcare_column_name("patient", "date of birth", "dt") }}
-- → patient_date_of_birth_dt

{{ generate_healthcare_column_name("claim", "total charge", "amt") }}
-- → claim_total_charge_amt

{{ generate_healthcare_column_name("provider", "npi", "id") }}
-- → provider_npi_id

{{ generate_healthcare_column_name("member", "medicare eligible", "ind") }}
-- → member_medicare_eligible_ind
```

Raises a `compiler_error` if the representation class is not on the approved list.

---

### `generate_healthcare_model_stub(entity, columns)`

Generates a SELECT stub with ISO-11179-compliant aliases from a list of source columns. Useful when staging a new raw table.

```sql
{{ generate_healthcare_model_stub("claim", [
  ("clm_id",        "claim",    "id",           "id"),
  ("member_id",     "member",   "id",           "id"),
  ("admit_date",    "claim",    "admit",        "dt"),
  ("total_charge",  "claim",    "total_charge", "amt"),
  ("primary_icd",   "diagnosis","primary",      "cd")
]) }}
```

Output:

```sql
select
  clm_id       as claim_id,
  member_id    as member_id,
  admit_date   as claim_admit_dt,
  total_charge as claim_total_charge_amt,
  primary_icd  as diagnosis_primary_cd
from {{ source('raw', 'claim') }}
```

---

## Representation class suffixes

These are the only approved suffixes in this package. Every column name must end with one.

| Suffix | Meaning | Healthcare examples |
|--------|---------|-------------------|
| `_id` | Identifier | `patient_id`, `claim_id`, `provider_npi_id` |
| `_cd` | Code | `icd10_cd`, `cpt_cd`, `ndc_cd`, `taxonomy_cd` |
| `_dt` | Date | `admit_dt`, `discharge_dt`, `birth_dt` |
| `_ts` | Timestamp | `created_ts`, `updated_ts`, `adjudicated_ts` |
| `_nm` | Name | `provider_nm`, `facility_nm`, `plan_nm` |
| `_amt` | Monetary amount | `allowed_amt`, `paid_amt`, `charge_amt` |
| `_qty` | Quantity | `days_supply_qty`, `units_qty` |
| `_cnt` | Count | `claim_line_cnt`, `member_cnt` |
| `_pct` | Percentage / rate | `copay_pct`, `coinsurance_pct` |
| `_ind` | Boolean indicator | `active_ind`, `medicare_ind`, `inpatient_ind` |
| `_txt` | Free text | `note_txt`, `auth_reason_txt` |
| `_nbr` | Number | `sequence_nbr`, `line_nbr` |
| `_yr` | Year | `service_yr`, `plan_yr` |
| `_mo` | Month | `service_mo` |
| `_addr` | Address | `billing_addr`, `mailing_addr` |
| `_url` | URL / URI | `resource_url`, `fhir_url` |
| `_src` | Source system | `data_src`, `system_src` |
| `_key` | Surrogate / composite key | `member_key`, `encounter_key` |

The full definition of every term behind these conventions is at **[mdatool.com/glossary](https://www.mdatool.com/glossary)**.

---

## Real-world examples

### Claims pipeline

```sql
-- models/staging/stg_claims.sql
select
    claim_id,
    member_id,
    rendering_provider_npi_id,

    -- dates
    claim_service_from_dt,
    claim_service_to_dt,
    claim_admit_dt,
    claim_discharge_dt,

    -- diagnosis codes
    primary_diagnosis_cd,        -- ICD-10-CM
    admitting_diagnosis_cd,

    -- financials
    claim_total_charge_amt,
    claim_allowed_amt,
    claim_paid_amt,
    member_copay_amt,
    member_coinsurance_pct,

    -- indicators
    inpatient_ind,
    emergency_ind,
    coordination_of_benefits_ind,

    -- metadata
    claim_status_cd,
    claim_line_cnt,
    data_src,
    created_ts

from {{ source('raw', 'claims') }}
```

### Member enrollment

```sql
-- models/staging/stg_members.sql
select
    member_id,
    subscriber_id,
    plan_id,

    -- demographics
    member_first_nm,
    member_last_nm,
    member_birth_dt,
    member_gender_cd,
    member_zip_cd,

    -- eligibility
    enrollment_start_dt,
    enrollment_end_dt,
    medicare_ind,
    medicaid_ind,
    dual_eligible_ind,

    created_ts,
    updated_ts

from {{ source('raw', 'members') }}
```

### Provider credentialing

```sql
-- models/staging/stg_providers.sql
select
    provider_npi_id,
    provider_first_nm,
    provider_last_nm,
    organization_nm,

    primary_taxonomy_cd,
    provider_state_cd,
    credential_expiry_dt,

    active_ind,
    in_network_ind,
    group_practice_id,

    data_src,
    created_ts

from {{ source('raw', 'providers') }}
```

---

## What not to name columns

| Bad | Why | Good |
|-----|-----|------|
| `patientDOB` | camelCase, no suffix | `patient_birth_dt` |
| `date` | ambiguous, no entity, no suffix | `claim_admit_dt` |
| `amount` | ambiguous, no entity, no suffix | `claim_allowed_amt` |
| `flag` | generic, no entity | `inpatient_ind` |
| `provider_info` | `_info` is banned | `provider_taxonomy_cd` |
| `claim_data` | `_data` is banned | `claim_total_charge_amt` |
| `npi` | no representation suffix | `provider_npi_id` |
| `icd10` | no representation suffix | `primary_diagnosis_cd` |

---

## Full reference

Every term, abbreviation, and naming convention used in healthcare data pipelines is documented at:

**[mdatool.com/glossary](https://www.mdatool.com/glossary)**

100,000+ ISO-11179 standard terms across clinical, claims, pharmacy, member, provider, quality, finance, and more — free for individuals.

---

## Contributing

Pull requests welcome. To add a representation class or entity vocabulary, open an issue referencing the ISO-11179 definition and a mdatool glossary link.

## License

MIT
