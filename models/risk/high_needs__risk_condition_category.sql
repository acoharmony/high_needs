{% set pediatric_copd = [
    'J410', 'J411', 'J418', 'J42', 'J430', 'J431', 'J432', 'J438', 'J439', 'J440', 'J441', 'J449', 'J982', 'J983'
] %}

with scored as (

    select
        diagnosis.person_id
        , diagnosis.data_source
        , diagnosis.check_date
        , diagnosis.diagnosis_code
        , demographics.age
        , demographics.sex_code
    from {{ ref('high_needs__risk_diagnosis') }} as diagnosis
    inner join {{ ref('high_needs__risk_demographics') }} as demographics
        on demographics.person_id = diagnosis.person_id
        and demographics.data_source = diagnosis.data_source
        and demographics.check_date = diagnosis.check_date
    where demographics.age is not null
        and demographics.sex_code is not null

)

, models as (

    select 'v28' as model
    union all
    select 'v24' as model

)

, age_screened as (

    select
        scored.person_id
        , scored.data_source
        , scored.check_date
        , scored.diagnosis_code
        , scored.age
        , scored.sex_code
        , models.model
    from scored
    cross join models
    left join {{ ref('high_needs__mce_age') }} as mce
        on mce.model = models.model
        and mce.icd10_code = scored.diagnosis_code
    where mce.icd10_code is null
        or (
            (mce.min_age is null or scored.age >= mce.min_age)
            and (mce.max_age is null or scored.age <= mce.max_age)
        )

)

, edit_codes as (

    select distinct
        model
        , icd10_code
    from {{ ref('high_needs__hcc_edit') }}

)

, edited as (

    select
        age_screened.person_id
        , age_screened.data_source
        , age_screened.check_date
        , age_screened.model
        , edits.cc
    from age_screened
    inner join {{ ref('high_needs__hcc_edit') }} as edits
        on edits.model = age_screened.model
        and edits.icd10_code = age_screened.diagnosis_code
        and (edits.min_age is null or age_screened.age >= edits.min_age)
        and (edits.max_age is null or age_screened.age <= edits.max_age)
        and coalesce(edits.sex, '') in ('', age_screened.sex_code)

)

, mapped as (

    select
        age_screened.person_id
        , age_screened.data_source
        , age_screened.check_date
        , age_screened.model
        , icd.cc
    from age_screened
    inner join {{ ref('high_needs__icd_cc') }} as icd
        on icd.model = age_screened.model
        and icd.icd10_code = age_screened.diagnosis_code
    left join edit_codes
        on edit_codes.model = age_screened.model
        and edit_codes.icd10_code = age_screened.diagnosis_code
    where edit_codes.icd10_code is null

)

, esrd_handled as (

    select
        person_id
        , data_source
        , check_date
        , diagnosis_code
        , case
            when sex_code = '2' and diagnosis_code in ('D66', 'D67') then 48
            when age < 18 and diagnosis_code in ('{{ pediatric_copd | join("', '") }}') then 112
        end as cc
        , case
            when sex_code = '2' and diagnosis_code in ('D66', 'D67') then 1
            when age < 18 and diagnosis_code in ('{{ pediatric_copd | join("', '") }}') then 1
            when diagnosis_code = 'F3481' and (age < 6 or age > 18) then 1
            else 0
        end as handled
    from scored

)

, esrd_special as (

    select
        person_id
        , data_source
        , check_date
        , 'esrd' as model
        , cc
    from esrd_handled
    where handled = 1
        and cc is not null

)

, esrd_mapped as (

    select
        scored.person_id
        , scored.data_source
        , scored.check_date
        , 'esrd' as model
        , icd.cc
    from scored
    inner join {{ ref('high_needs__icd_cc') }} as icd
        on icd.model = 'esrd'
        and icd.icd10_code = scored.diagnosis_code
    left join esrd_handled
        on esrd_handled.person_id = scored.person_id
        and esrd_handled.data_source = scored.data_source
        and esrd_handled.check_date = scored.check_date
        and esrd_handled.diagnosis_code = scored.diagnosis_code
    where coalesce(esrd_handled.handled, 0) = 0

)

select distinct
    person_id
    , data_source
    , check_date
    , model
    , cc
from edited

union

select distinct
    person_id
    , data_source
    , check_date
    , model
    , cc
from mapped

union

select distinct
    person_id
    , data_source
    , check_date
    , model
    , cc
from esrd_special

union

select distinct
    person_id
    , data_source
    , check_date
    , model
    , cc
from esrd_mapped
