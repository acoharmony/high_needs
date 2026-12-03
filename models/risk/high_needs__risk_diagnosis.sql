{#-
  Inpatient bill prefixes 11 and 41 pass with no procedure screen. Outpatient
  prefixes and a professional claim (null bill type) pass when one line on the
  claim carries a CPT/HCPCS code from the list for the service year, or the
  earliest list when the service year is earlier than every published list.
  Frequency 8 voids the claim. Tuva medical_claim has no CMS specialty, so the
  concurrent model uses this same CPT/HCPCS filter.
-#}
{% set inpatient_prefixes = ['11', '41'] %}
{% set outpatient_prefixes = ['12', '13', '43', '71', '73', '76', '77', '85'] %}

with lines as (

    select
        claims.person_id
        , claims.data_source
        , claims.claim_id
        , claims.service_date
        , claims.bill_prefix
        , claims.bill_frequency
        , claims.hcpcs_code
        , checks.check_date
        , cast(extract(year from claims.service_date) as integer) as service_year
        {% for i in range(1, 26) %}
        , claims.diagnosis_code_{{ i }}
        {% endfor %}
    from {{ ref('high_needs__stg_medical_claim') }} as claims
    inner join {{ ref('high_needs__int_person_check') }} as checks
        on checks.person_id = claims.person_id
        and checks.data_source = claims.data_source
        and claims.service_date >= checks.lookback_start_12
        and claims.service_date <= checks.lookback_end

)

, list_years as (

    select distinct list_year
    from {{ ref('high_needs__eligible_hcpcs') }}

)

, list_for_year as (

    select
        service_years.service_year
        , coalesce(
            max(list_years.list_year)
            , (select min(list_year) from list_years)
        ) as list_year
    from (select distinct service_year from lines) as service_years
    left join list_years
        on list_years.list_year <= service_years.service_year
    group by service_years.service_year

)

, dated as (

    select
        lines.*
        , list_for_year.list_year
    from lines
    inner join list_for_year
        on list_for_year.service_year = lines.service_year

)

, hcpcs_claim as (

    select distinct
        dated.person_id
        , dated.data_source
        , dated.check_date
        , dated.claim_id
    from dated
    inner join {{ ref('high_needs__eligible_hcpcs') }} as eligible
        on eligible.list_year = dated.list_year
        and eligible.hcpcs_code = dated.hcpcs_code
    where dated.bill_frequency is distinct from '8'
        and (
            dated.bill_prefix is null
            or dated.bill_prefix in ('{{ outpatient_prefixes | join("', '") }}')
        )

)

, passing as (

    select dated.*
    from dated
    left join hcpcs_claim
        on hcpcs_claim.person_id = dated.person_id
        and hcpcs_claim.data_source = dated.data_source
        and hcpcs_claim.check_date = dated.check_date
        and hcpcs_claim.claim_id = dated.claim_id
    where dated.bill_frequency is distinct from '8'
        and (
            dated.bill_prefix in ('{{ inpatient_prefixes | join("', '") }}')
            or (
                (
                    dated.bill_prefix is null
                    or dated.bill_prefix in ('{{ outpatient_prefixes | join("', '") }}')
                )
                and hcpcs_claim.claim_id is not null
            )
        )

)

, diagnosed as (

    {% for i in range(1, 26) %}
    select
        person_id
        , data_source
        , check_date
        , diagnosis_code_{{ i }} as diagnosis_code
    from passing
    where diagnosis_code_{{ i }} is not null
        and diagnosis_code_{{ i }} <> ''
    {% if not loop.last %}
    union all
    {% endif %}
    {% endfor %}

)

select distinct
    person_id
    , data_source
    , check_date
    , diagnosis_code
from diagnosed
