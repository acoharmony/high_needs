with criteria as (

    select *
    from {{ ref('high_needs__criteria_by_check') }}

)

, beneficiary as (

    select *
    from {{ ref('high_needs__beneficiary') }}

)

, failures as (

    select 'check_count' as reason
    from criteria
    having count(*) <> 39

    union all

    select 'october_observed'
    from criteria
    where check_date = cast('2027-10-01' as date)

    union all

    select 'january_basis'
    from criteria
    where check_date = cast('2027-01-01' as date)
        and check_basis <> 'alignment_effective_check'

    union all

    select 'july_basis'
    from criteria
    where check_date = cast('2027-07-01' as date)
        and check_basis <> 'observed_quarterly_check'

    union all

    select 'january_window'
    from criteria
    where check_date = cast('2027-01-01' as date)
        and (
            lookback_start_12 <> cast('2025-11-01' as date)
            or lookback_end <> cast('2026-10-31' as date)
            or lookback_start_60 <> cast('2021-11-01' as date)
        )

    union all

    select 'inpatient_mobility'
    from criteria
    where person_id = 'inpatient_mobility'
        and check_date = cast('2027-01-01' as date)
        and (
            not criterion_mobility_impairment
            or not criteria_any_met
            or criteria_met <> 'mobility_impairment'
            or risk_score_status <> 'not_supplied'
        )

    union all

    select 'two_dates_january'
    from criteria
    where person_id = 'two_dates_mobility'
        and check_date = cast('2027-01-01' as date)
        and (
            not criterion_mobility_impairment
            or mobility_other_service_date_count <> 2
        )

    union all

    select 'two_dates_july_outside_window'
    from criteria
    where person_id = 'two_dates_mobility'
        and check_date = cast('2027-07-01' as date)
        and criterion_mobility_impairment

    union all

    select 'one_date_not_enough'
    from criteria
    where person_id = 'one_date_mobility'
        and criterion_mobility_impairment

    union all

    select 'frailty_dme'
    from criteria
    where person_id = 'frailty_dme'
        and check_date = cast('2027-01-01' as date)
        and (
            not criterion_dme_frailty
            or criterion_mobility_impairment
            or frailty_dme_service_date_count <> 1
        )

    union all

    select 'snf_50'
    from criteria
    where person_id = 'snf_50'
        and check_date = cast('2027-01-01' as date)
        and (snf_days <> 50 or not criterion_snf_45_days)

    union all

    select 'snf_10'
    from criteria
    where person_id = 'snf_10'
        and check_date = cast('2027-01-01' as date)
        and (snf_days <> 10 or criterion_snf_45_days)

    union all

    select 'unplanned_january'
    from criteria
    where person_id = 'unplanned_two'
        and check_date = cast('2027-01-01' as date)
        and (
            unplanned_admission_count <> 2
            or not criterion_moderate_risk_plus_admissions
            or criterion_ad_or_concurrent_risk_score
        )

    union all

    select 'unplanned_april_one_admission'
    from criteria
    where person_id = 'unplanned_two'
        and check_date = cast('2027-04-01' as date)
        and (
            unplanned_admission_count <> 1
            or criterion_moderate_risk_plus_admissions
        )

    union all

    select 'high_risk_threshold'
    from criteria
    where person_id = 'high_risk'
        and check_date = cast('2027-01-01' as date)
        and (
            not criterion_ad_or_concurrent_risk_score
            or criterion_esrd_risk_score
            or criterion_moderate_risk_plus_admissions
            or risk_score_status <> 'supplied'
        )

    union all

    select 'esrd_gates_ad_score'
    from criteria
    where person_id = 'esrd_high'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or criterion_ad_or_concurrent_risk_score
            or not criterion_esrd_risk_score
            or not criterion_high_risk_score
        )

    union all

    select 'kim_threshold'
    from criteria
    where person_id = 'kim'
        and check_date = cast('2027-01-01' as date)
        and not criterion_claims_frailty_index

    union all

    select 'kim_below_threshold'
    from criteria
    where person_id = 'kim_below'
        and check_date = cast('2027-01-01' as date)
        and criterion_claims_frailty_index

    union all

    select 'july_only_earlier_checks'
    from criteria
    where person_id = 'july_only'
        and check_date < cast('2027-07-01' as date)
        and criterion_mobility_impairment

    union all

    select 'july_only_july'
    from criteria
    where person_id = 'july_only'
        and check_date = cast('2027-07-01' as date)
        and not criterion_mobility_impairment

    union all

    select 'feed_meets_nothing'
    from criteria
    where person_id = 'feed_coverage'
        and criteria_any_met

    union all

    select 'sticky_two_dates'
    from beneficiary
    where person_id = 'two_dates_mobility'
        and (
            not high_needs
            or first_high_needs_check_date <> cast('2027-01-01' as date)
        )

    union all

    select 'sticky_july_only'
    from beneficiary
    where person_id = 'july_only'
        and (
            not high_needs
            or first_high_needs_check_date <> cast('2027-07-01' as date)
            or criteria_met_at_first_check <> 'mobility_impairment'
        )

    union all

    select 'one_date_not_high_needs'
    from beneficiary
    where person_id = 'one_date_mobility'
        and (high_needs or first_high_needs_check_date is not null)

    union all

    select 'esrd_status_11'
    from criteria
    where person_id = 'esrd_high'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or not esrd_from_medicare_status
            or esrd_from_original_reason
        )

    union all

    select 'esrd_status_21'
    from criteria
    where person_id = 'frailty_dme'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or not esrd_from_medicare_status
            or esrd_from_original_reason
            or criterion_esrd_risk_score
            or not criterion_dme_frailty
        )

    union all

    select 'esrd_status_31'
    from criteria
    where person_id = 'snf_10'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or not esrd_from_medicare_status
            or esrd_from_original_reason
            or criterion_esrd_risk_score
            or criterion_snf_45_days
        )

    union all

    select 'esrd_reason_2'
    from criteria
    where person_id = 'one_date_mobility'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or esrd_from_medicare_status
            or not esrd_from_original_reason
            or criteria_any_met
        )

    union all

    select 'esrd_reason_3'
    from criteria
    where person_id = 'kim_below'
        and check_date = cast('2027-01-01' as date)
        and (
            not has_esrd
            or esrd_from_medicare_status
            or not esrd_from_original_reason
            or criterion_claims_frailty_index
            or criteria_any_met
        )

)

select reason
from failures
