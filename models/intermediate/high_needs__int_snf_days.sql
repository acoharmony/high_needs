with spans as (

    select
        claims.person_id
        , claims.data_source
        , claims.claim_id
        , checks.check_date
        , greatest(claims.service_date, checks.lookback_start_12) as clipped_start
        , least(claims.service_end_date, checks.lookback_end) as clipped_end
    from {{ ref('high_needs__stg_medical_claim') }} as claims
    inner join {{ ref('high_needs__int_checks') }} as checks
        on checks.data_source = claims.data_source
        and claims.service_date <= checks.lookback_end
        and claims.service_end_date >= checks.lookback_start_12
    where claims.is_snf

)

, days as (

    select distinct
        spans.person_id
        , spans.data_source
        , spans.check_date
        , {{ dbt.dateadd('day', 'offsets.day_offset', 'spans.clipped_start') }} as snf_day
    from spans
    inner join {{ ref('high_needs__day_offset') }} as offsets
        on offsets.day_offset <= {{ dbt.datediff('spans.clipped_start', 'spans.clipped_end', 'day') }}
    where spans.clipped_start <= spans.clipped_end

)

select
    person_id
    , data_source
    , check_date
    , count(distinct snf_day) as snf_days
from days
group by
    person_id
    , data_source
    , check_date
