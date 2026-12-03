with admissions as (

    select distinct
        claims.person_id
        , claims.data_source
        , claims.claim_id
        , claims.service_date
        , checks.check_date
    from {{ ref('high_needs__stg_medical_claim') }} as claims
    inner join {{ ref('high_needs__int_checks') }} as checks
        on checks.data_source = claims.data_source
        and claims.service_date >= checks.lookback_start_12
        and claims.service_date <= checks.lookback_end
    where claims.is_inpatient
        and claims.admit_type_code is not null
        and claims.admit_type_code <> '3'

)

select
    person_id
    , data_source
    , check_date
    , count(distinct claim_id) as unplanned_admission_count
from admissions
group by
    person_id
    , data_source
    , check_date
