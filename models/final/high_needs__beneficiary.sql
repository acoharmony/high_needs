{{ config(
    materialized='table',
    alias='beneficiary',
    schema='high_needs'
) }}

with checks as (

    select *
    from {{ ref('high_needs__criteria_by_check') }}

)

, rolled as (

    select
        person_id
        , data_source
        , max(member_id) as member_id
        , max(performance_year) as performance_year
        , count(*) as checks_evaluated
        , min(case when criteria_any_met then check_date end) as first_high_needs_check_date
        , max(case when criteria_any_met then 1 else 0 end) = 1 as high_needs
        , max(case when criterion_mobility_impairment then 1 else 0 end) = 1 as mobility_impairment
        , max(case when criterion_dme_frailty then 1 else 0 end) = 1 as dme_frailty
        , max(case when criterion_claims_frailty_index then 1 else 0 end) = 1 as claims_frailty_index
        , max(case when criterion_ad_or_concurrent_risk_score then 1 else 0 end) = 1 as ad_or_concurrent_risk_score
        , max(case when criterion_esrd_risk_score then 1 else 0 end) = 1 as esrd_risk_score
        , max(case when criterion_high_risk_score then 1 else 0 end) = 1 as high_risk_score
        , max(case when criterion_moderate_risk_plus_admissions then 1 else 0 end) = 1 as moderate_risk_plus_admissions
        , max(case when criterion_snf_45_days then 1 else 0 end) = 1 as snf_45_days
    from checks
    group by
        person_id
        , data_source

)

select
    rolled.person_id
    , rolled.member_id
    , rolled.data_source
    , rolled.performance_year
    , rolled.checks_evaluated
    , rolled.high_needs
    , rolled.first_high_needs_check_date
    , first_check.criteria_met as criteria_met_at_first_check
    , first_check.check_basis as first_check_basis
    , rolled.mobility_impairment
    , rolled.dme_frailty
    , rolled.claims_frailty_index
    , rolled.ad_or_concurrent_risk_score
    , rolled.esrd_risk_score
    , rolled.high_risk_score
    , rolled.moderate_risk_plus_admissions
    , rolled.snf_45_days
from rolled
left join checks as first_check
    on first_check.person_id = rolled.person_id
    and first_check.data_source = rolled.data_source
    and first_check.check_date = rolled.first_high_needs_check_date
