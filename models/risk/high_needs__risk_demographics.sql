with spans as (

    select
        checks.person_id
        , checks.data_source
        , checks.check_date
        , eligibility.gender
        , eligibility.birth_date
        , eligibility.original_reason_entitlement_code
        , eligibility.dual_status_code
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

, chosen as (

    select
        person_id
        , data_source
        , check_date
        , {{ high_needs_age('birth_date', 'check_date') }} as age
        , case
            when gender in ('f', 'female', '2') then '2'
            when gender in ('m', 'male', '1') then '1'
        end as sex_code
        , case
            when original_reason_entitlement_code is null or trim(original_reason_entitlement_code) = '' then '0'
            else trim(original_reason_entitlement_code)
        end as orec
        , case
            when dual_status_code is null or trim(dual_status_code) = '' then 'none'
            when lpad(trim(dual_status_code), 2, '0') in ('02', '04', '08') then 'full'
            when lpad(trim(dual_status_code), 2, '0') in ('01', '03', '05', '06') then 'partial'
            else 'none'
        end as dual_segment
    from spans
    where row_num = 1

)

select
    person_id
    , data_source
    , check_date
    , age
    , sex_code
    , orec
    , dual_segment = 'full' as full_benefit_dual
    , dual_segment = 'partial' as partial_benefit_dual
    , coalesce(age >= 65, false) as aged
    , coalesce(age < 65 and orec <> '0', false) as disabled
    , case
        when sex_code = '2' then 'Female'
        when sex_code = '1' then 'Male'
    end as sex_name
    , case
        when age >= 65 then 'Aged'
        when age is not null then 'NonAged'
    end as age_label
    , case
        when age is null or sex_code is null then null
        else 'community_'
            || case dual_segment
                when 'full' then 'fbdual'
                when 'partial' then 'pbdual'
                else 'nondual'
            end
            || '_'
            || case when age >= 65 then 'aged' else 'disabled' end
    end as v28_segment
    , case
        when age is null or sex_code is null then null
        else case when sex_code = '2' then 'F' else 'M' end || {{ high_needs_age_band('age') }}
    end as demo_variable
from chosen
