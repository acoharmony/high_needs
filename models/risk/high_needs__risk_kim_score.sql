with claims as (

    select
        claims.person_id
        , claims.data_source
        , claims.service_date
        , claims.hcpcs_code
        , checks.check_date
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

, diagnoses as (

    {% for i in range(1, 26) %}
    select
        person_id
        , data_source
        , check_date
        , case
            when service_date < cast('2015-10-01' as date) then 9
            else 10
        end as icd_version
        , diagnosis_code_{{ i }} as dx
    from claims
    where diagnosis_code_{{ i }} is not null
        and diagnosis_code_{{ i }} <> ''
    {% if not loop.last %}
    union all
    {% endif %}
    {% endfor %}

)

, diseases as (

    select distinct
        diagnoses.person_id
        , diagnoses.data_source
        , diagnoses.check_date
        , lookup.disease_number
    from diagnoses
    inner join {{ ref('high_needs__kim_dx') }} as lookup
        on lookup.icd_version = diagnoses.icd_version
        and lookup.dx = diagnoses.dx

    union

    select distinct
        claims.person_id
        , claims.data_source
        , claims.check_date
        , lookup.disease_number
    from claims
    inner join {{ ref('high_needs__kim_px') }} as lookup
        on length(claims.hcpcs_code) = 5
        and upper(substring(claims.hcpcs_code, 5, 1)) = lower(substring(claims.hcpcs_code, 5, 1))
        and claims.hcpcs_code >= lookup.range_start
        and claims.hcpcs_code <= lookup.range_stop

)

, weights as (

    select
        diseases.person_id
        , diseases.data_source
        , diseases.check_date
        , sum(coalesce(kim_weight.weight, 0)) as weight_sum
    from diseases
    left join {{ ref('high_needs__kim_weight') }} as kim_weight
        on kim_weight.disease_number = diseases.disease_number
    group by diseases.person_id, diseases.data_source, diseases.check_date

)

select
    demographics.person_id
    , demographics.data_source
    , demographics.check_date
    , round(coalesce(weights.weight_sum, 0) + 0.10288, 6) as kim_frailty_score
from {{ ref('high_needs__risk_demographics') }} as demographics
left join weights
    on weights.person_id = demographics.person_id
    and weights.data_source = demographics.data_source
    and weights.check_date = demographics.check_date
where demographics.age is not null
    and demographics.sex_code is not null
