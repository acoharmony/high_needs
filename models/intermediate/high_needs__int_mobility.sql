with diagnosis as (

    {% for i in range(1, 26) %}
    select
        person_id
        , data_source
        , claim_id
        , service_date
        , is_inpatient
        , diagnosis_code_{{ i }} as diagnosis_code
    from {{ ref('high_needs__stg_medical_claim') }}
    where diagnosis_code_{{ i }} is not null
        and diagnosis_code_{{ i }} <> ''
    {% if not loop.last %}
    union all
    {% endif %}
    {% endfor %}

)

, matched as (

    select
        diagnosis.person_id
        , diagnosis.data_source
        , diagnosis.claim_id
        , diagnosis.service_date
        , diagnosis.is_inpatient
        , checks.check_date
    from diagnosis
    inner join {{ ref('high_needs__mobility_icd10') }} as codes
        on codes.icd10_code = diagnosis.diagnosis_code
    inner join {{ ref('high_needs__int_checks') }} as checks
        on checks.data_source = diagnosis.data_source
        and diagnosis.service_date >= checks.lookback_start_12
        and diagnosis.service_date <= checks.lookback_end

)

select
    person_id
    , data_source
    , check_date
    , count(distinct case when is_inpatient then claim_id end) as mobility_inpatient_claim_count
    , count(distinct case when not is_inpatient then service_date end) as mobility_other_service_date_count
from matched
group by
    person_id
    , data_source
    , check_date
