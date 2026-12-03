{{ config(
    materialized='table',
    alias='criteria_by_check',
    schema='high_needs'
) }}

with scored as (

    select
        checks.person_id
        , checks.member_id
        , checks.data_source
        , checks.performance_year
        , checks.check_date
        , checks.check_basis
        , checks.lookback_start_12
        , checks.lookback_start_60
        , checks.lookback_end
        , coalesce(mobility.mobility_inpatient_claim_count, 0) as mobility_inpatient_claim_count
        , coalesce(mobility.mobility_other_service_date_count, 0) as mobility_other_service_date_count
        , coalesce(frailty.frailty_dme_service_date_count, 0) as frailty_dme_service_date_count
        , coalesce(admissions.unplanned_admission_count, 0) as unplanned_admission_count
        , coalesce(snf.snf_days, 0) as snf_days
        , coalesce(esrd.has_esrd, false) as has_esrd
        , coalesce(esrd.esrd_from_medicare_status, false) as esrd_from_medicare_status
        , coalesce(esrd.esrd_from_original_reason, false) as esrd_from_original_reason
        , scores.ad_risk_score
        , scores.esrd_risk_score
        , scores.kim_frailty_score
        , case
            when scores.person_id is null then 'not_supplied'
            else 'supplied'
          end as risk_score_status
    from {{ ref('high_needs__int_person_check') }} as checks
    left join {{ ref('high_needs__int_mobility') }} as mobility
        on mobility.person_id = checks.person_id
        and mobility.data_source = checks.data_source
        and mobility.check_date = checks.check_date
    left join {{ ref('high_needs__int_frailty_dme') }} as frailty
        on frailty.person_id = checks.person_id
        and frailty.data_source = checks.data_source
        and frailty.check_date = checks.check_date
    left join {{ ref('high_needs__int_unplanned_admissions') }} as admissions
        on admissions.person_id = checks.person_id
        and admissions.data_source = checks.data_source
        and admissions.check_date = checks.check_date
    left join {{ ref('high_needs__int_snf_days') }} as snf
        on snf.person_id = checks.person_id
        and snf.data_source = checks.data_source
        and snf.check_date = checks.check_date
    left join {{ ref('high_needs__int_esrd') }} as esrd
        on esrd.person_id = checks.person_id
        and esrd.data_source = checks.data_source
        and esrd.check_date = checks.check_date
    left join {{ ref('high_needs__stg_risk_scores') }} as scores
        on scores.person_id = checks.person_id
        and scores.data_source = checks.data_source
        and scores.check_date = checks.check_date

)

, flagged as (

    select
        scored.*
        , mobility_inpatient_claim_count >= 1
            or mobility_other_service_date_count >= 2 as criterion_mobility_impairment
        , frailty_dme_service_date_count >= 1 as criterion_dme_frailty
        , kim_frailty_score >= 0.35 as criterion_claims_frailty_index
        , (not has_esrd) and ad_risk_score >= 3.0 as criterion_ad_or_concurrent_risk_score
        , has_esrd and esrd_risk_score >= 0.35 as criterion_esrd_risk_score
        , unplanned_admission_count >= 2
            and (
                ((not has_esrd) and ad_risk_score >= 2.0 and ad_risk_score < 3.0)
                or (has_esrd and esrd_risk_score >= 0.24 and esrd_risk_score < 0.35)
            ) as criterion_moderate_risk_plus_admissions
        , snf_days >= 45 as criterion_snf_45_days
    from scored

)

select
    person_id
    , member_id
    , data_source
    , performance_year
    , check_date
    , check_basis
    , lookback_start_12
    , lookback_start_60
    , lookback_end
    , criterion_mobility_impairment
    , criterion_dme_frailty
    , coalesce(criterion_claims_frailty_index, false) as criterion_claims_frailty_index
    , coalesce(criterion_ad_or_concurrent_risk_score, false) as criterion_ad_or_concurrent_risk_score
    , coalesce(criterion_esrd_risk_score, false) as criterion_esrd_risk_score
    , coalesce(criterion_ad_or_concurrent_risk_score, false)
        or coalesce(criterion_esrd_risk_score, false) as criterion_high_risk_score
    , coalesce(criterion_moderate_risk_plus_admissions, false) as criterion_moderate_risk_plus_admissions
    , criterion_snf_45_days
    , criterion_mobility_impairment
        or criterion_dme_frailty
        or coalesce(criterion_claims_frailty_index, false)
        or coalesce(criterion_ad_or_concurrent_risk_score, false)
        or coalesce(criterion_esrd_risk_score, false)
        or coalesce(criterion_moderate_risk_plus_admissions, false)
        or criterion_snf_45_days as criteria_any_met
    , rtrim(concat(
        case when criterion_mobility_impairment then 'mobility_impairment, ' else '' end
        , case when criterion_dme_frailty then 'dme_frailty, ' else '' end
        , case when coalesce(criterion_claims_frailty_index, false) then 'claims_frailty_index, ' else '' end
        , case when coalesce(criterion_ad_or_concurrent_risk_score, false) then 'ad_or_concurrent_risk_score, ' else '' end
        , case when coalesce(criterion_esrd_risk_score, false) then 'esrd_risk_score, ' else '' end
        , case when coalesce(criterion_moderate_risk_plus_admissions, false) then 'moderate_risk_plus_admissions, ' else '' end
        , case when criterion_snf_45_days then 'snf_45_days, ' else '' end
    ), ', ') as criteria_met
    , mobility_inpatient_claim_count
    , mobility_other_service_date_count
    , frailty_dme_service_date_count
    , unplanned_admission_count
    , snf_days
    , has_esrd
    , esrd_from_medicare_status
    , esrd_from_original_reason
    , ad_risk_score
    , esrd_risk_score
    , kim_frailty_score
    , risk_score_status
from flagged
