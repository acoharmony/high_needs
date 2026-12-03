with matched as (

    select
        claims.person_id
        , claims.data_source
        , claims.service_date
        , checks.check_date
    from {{ ref('high_needs__stg_medical_claim') }} as claims
    inner join {{ ref('high_needs__frailty_hcpcs') }} as codes
        on codes.hcpcs_code = claims.hcpcs_code
    inner join {{ ref('high_needs__int_checks') }} as checks
        on checks.data_source = claims.data_source
        and claims.service_date >= checks.lookback_start_60
        and claims.service_date <= checks.lookback_end
    where claims.hcpcs_code is not null
        and claims.hcpcs_code <> ''

)

select
    person_id
    , data_source
    , check_date
    , count(distinct service_date) as frailty_dme_service_date_count
from matched
group by
    person_id
    , data_source
    , check_date
