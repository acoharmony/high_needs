with spans as (

    select
        checks.person_id
        , checks.data_source
        , checks.check_date
        , eligibility.medicare_status_code
        , eligibility.original_reason_entitlement_code
        , row_number() over (
            partition by checks.person_id, checks.data_source, checks.check_date
            order by eligibility.enrollment_end_date desc, eligibility.enrollment_start_date desc
        ) as row_num
    from {{ ref('high_needs__int_person_check') }} as checks
    left join {{ ref('high_needs__stg_eligibility') }} as eligibility
        on eligibility.person_id = checks.person_id
        and eligibility.data_source = checks.data_source
        and eligibility.enrollment_start_date <= checks.lookback_end
        and eligibility.enrollment_end_date >= checks.lookback_start_12

)

select
    person_id
    , data_source
    , check_date
    , coalesce(medicare_status_code in ('11', '21', '31'), false) as esrd_from_medicare_status
    , coalesce(original_reason_entitlement_code in ('2', '3'), false) as esrd_from_original_reason
    , coalesce(medicare_status_code in ('11', '21', '31'), false)
        or coalesce(original_reason_entitlement_code in ('2', '3'), false) as has_esrd
from spans
where row_num = 1
