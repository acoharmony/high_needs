with flags as (

    select
        person_id
        , data_source
        , check_date
        , max(case when hcc in (8, 9, 10, 11, 12) then 1 else 0 end) as cancer
        , max(case when hcc in (17, 18, 19) then 1 else 0 end) as diabetes
        , max(case when hcc in (82, 83, 84) then 1 else 0 end) as card_resp_fail
        , max(case when hcc in (110, 111, 112) then 1 else 0 end) as copd
        , max(case when hcc in (134, 135, 136, 137, 138) then 1 else 0 end) as renal
        , max(case when hcc in (54, 55, 56) then 1 else 0 end) as substance
        , max(case when hcc in (57, 58, 59, 60) then 1 else 0 end) as psych
        , max(case when hcc = 47 then 1 else 0 end) as hcc_47
        , max(case when hcc = 85 then 1 else 0 end) as hcc_85
        , max(case when hcc = 96 then 1 else 0 end) as hcc_96
        , max(case when hcc = 6 then 1 else 0 end) as hcc_6
        , max(case when hcc = 34 then 1 else 0 end) as hcc_34
        , max(case when hcc = 46 then 1 else 0 end) as hcc_46
        , max(case when hcc = 110 then 1 else 0 end) as hcc_110
        , max(case when hcc = 176 then 1 else 0 end) as hcc_176
    from {{ ref('high_needs__risk_esrd_hcc') }}
    group by person_id, data_source, check_date

)

, people as (

    select
        demographics.person_id
        , demographics.data_source
        , demographics.check_date
        , demographics.demo_variable
        , demographics.sex_name
        , demographics.age_label
        , demographics.orec
        , demographics.aged
        , demographics.disabled
        , demographics.full_benefit_dual
        , demographics.partial_benefit_dual
        , coalesce(flags.cancer, 0) as cancer
        , coalesce(flags.diabetes, 0) as diabetes
        , coalesce(flags.card_resp_fail, 0) as card_resp_fail
        , coalesce(flags.copd, 0) as copd
        , coalesce(flags.renal, 0) as renal
        , coalesce(flags.substance, 0) as substance
        , coalesce(flags.psych, 0) as psych
        , coalesce(flags.hcc_47, 0) as hcc_47
        , coalesce(flags.hcc_85, 0) as hcc_85
        , coalesce(flags.hcc_96, 0) as hcc_96
        , coalesce(flags.hcc_6, 0) as hcc_6
        , coalesce(flags.hcc_34, 0) as hcc_34
        , coalesce(flags.hcc_46, 0) as hcc_46
        , coalesce(flags.hcc_110, 0) as hcc_110
        , coalesce(flags.hcc_176, 0) as hcc_176
    from {{ ref('high_needs__risk_demographics') }} as demographics
    left join flags
        on flags.person_id = demographics.person_id
        and flags.data_source = demographics.data_source
        and flags.check_date = demographics.check_date
    where demographics.age is not null
        and demographics.sex_code is not null

)

, terms as (

    select
        person_id
        , data_source
        , check_date
        , demo_variable as variable
    from people

    union

    select
        people.person_id
        , people.data_source
        , people.check_date
        , 'HCC' || cast(hcc.hcc as {{ dbt.type_string() }}) as variable
    from people
    inner join {{ ref('high_needs__risk_esrd_hcc') }} as hcc
        on hcc.person_id = people.person_id
        and hcc.data_source = people.data_source
        and hcc.check_date = people.check_date

    union

    select
        person_id
        , data_source
        , check_date
        , 'FBDual_' || sex_name || '_' || age_label as variable
    from people
    where full_benefit_dual

    union

    select
        person_id
        , data_source
        , check_date
        , 'PBDual_' || sex_name || '_' || age_label as variable
    from people
    where partial_benefit_dual
        and not full_benefit_dual

    union

    select
        person_id
        , data_source
        , check_date
        , 'OriginallyDisabled_' || sex_name as variable
    from people
    where orec = '1'
        and not disabled

    union

    select
        person_id
        , data_source
        , check_date
        , 'Originally_ESRD_' || sex_name as variable
    from people
    where orec in ('2', '3')
        and aged

    union

    select person_id, data_source, check_date, 'HCC47_gCancer'
    from people
    where hcc_47 = 1 and cancer = 1

    union

    select person_id, data_source, check_date, 'DIABETES_CHF'
    from people
    where diabetes = 1 and hcc_85 = 1

    union

    select person_id, data_source, check_date, 'CHF_gCopdCF'
    from people
    where hcc_85 = 1 and copd = 1

    union

    select person_id, data_source, check_date, 'HCC85_gRenal_V24'
    from people
    where hcc_85 = 1 and renal = 1

    union

    select person_id, data_source, check_date, 'gCopdCF_CARD_RESP_FAIL'
    from people
    where copd = 1 and card_resp_fail = 1

    union

    select person_id, data_source, check_date, 'HCC85_HCC96'
    from people
    where hcc_85 = 1 and hcc_96 = 1

    union

    select person_id, data_source, check_date, 'NONAGED_gSubUseDs_gPsych'
    from people
    where not aged and substance = 1 and psych = 1

    union

    select person_id, data_source, check_date, 'NONAGED_HCC6'
    from people
    where not aged and hcc_6 = 1

    union

    select person_id, data_source, check_date, 'NONAGED_HCC34'
    from people
    where not aged and hcc_34 = 1

    union

    select person_id, data_source, check_date, 'NONAGED_HCC46'
    from people
    where not aged and hcc_46 = 1

    union

    select person_id, data_source, check_date, 'NONAGED_HCC110'
    from people
    where not aged and hcc_110 = 1

    union

    select person_id, data_source, check_date, 'NONAGED_HCC176'
    from people
    where not aged and hcc_176 = 1

)

select
    terms.person_id
    , terms.data_source
    , terms.check_date
    , sum(coalesce(factors.relative_factor, 0)) as esrd_risk_score
from terms
left join {{ ref('high_needs__factor') }} as factors
    on factors.model = 'esrd'
    and factors.variable = terms.variable
    and factors.segment = 'all'
group by terms.person_id, terms.data_source, terms.check_date
