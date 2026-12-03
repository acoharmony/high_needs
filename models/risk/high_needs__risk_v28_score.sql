with flags as (

    select
        person_id
        , data_source
        , check_date
        , count(*) as hcc_count
        , max(case when hcc in (17, 18, 19, 20, 21, 22, 23) then 1 else 0 end) as cancer
        , max(case when hcc in (35, 36, 37, 38) then 1 else 0 end) as diabetes
        , max(case when hcc in (211, 212, 213) then 1 else 0 end) as card_resp_fail
        , max(case when hcc in (221, 222, 223, 224, 225, 226) then 1 else 0 end) as hf
        , max(case when hcc in (276, 277, 278, 279, 280) then 1 else 0 end) as chr_lung
        , max(case when hcc in (326, 327, 328, 329) then 1 else 0 end) as kidney
        , max(case when hcc in (135, 136, 137, 138, 139) then 1 else 0 end) as substance
        , max(case when hcc in (151, 152, 153, 154, 155) then 1 else 0 end) as psychiatric
        , max(case when hcc in (180, 181, 182, 190, 191, 192, 195, 196, 198, 199) then 1 else 0 end) as neuro
        , max(case when hcc in (379, 380, 381, 382) then 1 else 0 end) as ulcer
        , max(case when hcc = 238 then 1 else 0 end) as hcc_238
    from {{ ref('high_needs__risk_v28_hcc') }}
    group by person_id, data_source, check_date

)

, people as (

    select
        demographics.person_id
        , demographics.data_source
        , demographics.check_date
        , demographics.v28_segment
        , demographics.demo_variable
        , demographics.sex_name
        , demographics.orec
        , demographics.disabled
        , coalesce(flags.hcc_count, 0) as hcc_count
        , coalesce(flags.cancer, 0) as cancer
        , coalesce(flags.diabetes, 0) as diabetes
        , coalesce(flags.card_resp_fail, 0) as card_resp_fail
        , coalesce(flags.hf, 0) as hf
        , coalesce(flags.chr_lung, 0) as chr_lung
        , coalesce(flags.kidney, 0) as kidney
        , coalesce(flags.substance, 0) as substance
        , coalesce(flags.psychiatric, 0) as psychiatric
        , coalesce(flags.neuro, 0) as neuro
        , coalesce(flags.ulcer, 0) as ulcer
        , coalesce(flags.hcc_238, 0) as hcc_238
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
        , v28_segment as segment
        , demo_variable as variable
    from people

    union

    select
        person_id
        , data_source
        , check_date
        , v28_segment as segment
        , 'OriginallyDisabled_' || sex_name as variable
    from people
    where orec = '1'
        and not disabled

    union

    select
        people.person_id
        , people.data_source
        , people.check_date
        , people.v28_segment as segment
        , 'HCC' || cast(hcc.hcc as {{ dbt.type_string() }}) as variable
    from people
    inner join {{ ref('high_needs__risk_v28_hcc') }} as hcc
        on hcc.person_id = people.person_id
        and hcc.data_source = people.data_source
        and hcc.check_date = people.check_date

    union

    select person_id, data_source, check_date, v28_segment, 'DIABETES_HF_V28'
    from people
    where diabetes = 1 and hf = 1

    union

    select person_id, data_source, check_date, v28_segment, 'HF_CHR_LUNG_V28'
    from people
    where hf = 1 and chr_lung = 1

    union

    select person_id, data_source, check_date, v28_segment, 'HF_KIDNEY_V28'
    from people
    where hf = 1 and kidney = 1

    union

    select person_id, data_source, check_date, v28_segment, 'CHR_LUNG_CARD_RESP_FAIL_V28'
    from people
    where chr_lung = 1 and card_resp_fail = 1

    union

    select person_id, data_source, check_date, v28_segment, 'HF_HCC238_V28'
    from people
    where hf = 1 and hcc_238 = 1

    union

    select person_id, data_source, check_date, v28_segment, 'gSubUseDisorder_gPsych_V28'
    from people
    where substance = 1 and psychiatric = 1

    union

    select person_id, data_source, check_date, v28_segment, 'DISABLED_CANCER_V28'
    from people
    where disabled and cancer = 1

    union

    select person_id, data_source, check_date, v28_segment, 'DISABLED_NEURO_V28'
    from people
    where disabled and neuro = 1

    union

    select person_id, data_source, check_date, v28_segment, 'DISABLED_HF_V28'
    from people
    where disabled and hf = 1

    union

    select person_id, data_source, check_date, v28_segment, 'DISABLED_CHR_LUNG_V28'
    from people
    where disabled and chr_lung = 1

    union

    select person_id, data_source, check_date, v28_segment, 'DISABLED_ULCER_V28'
    from people
    where disabled and ulcer = 1

    union

    select
        person_id
        , data_source
        , check_date
        , v28_segment
        , case
            when hcc_count >= 10 then 'D10P'
            else 'D' || cast(hcc_count as {{ dbt.type_string() }})
        end as variable
    from people
    where hcc_count >= 1

)

select
    terms.person_id
    , terms.data_source
    , terms.check_date
    , sum(coalesce(factors.relative_factor, 0)) as v28_score
from terms
left join {{ ref('high_needs__factor') }} as factors
    on factors.model = 'v28'
    and factors.variable = terms.variable
    and factors.segment = terms.segment
group by terms.person_id, terms.data_source, terms.check_date
