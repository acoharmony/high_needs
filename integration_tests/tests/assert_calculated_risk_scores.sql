with expected as (

    select
        person_id
        , cast(check_date as date) as check_date
        , v28_score
        , concurrent_score
        , ad_risk_score
        , esrd_risk_score
        , kim_frailty_score
    from (
        values
            ('high_risk', '2027-01-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('high_risk', '2027-04-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('high_risk', '2027-07-01', 0.332, 0.134, 0.332, 0.577, 0.10288)
            , ('esrd_high', '2027-01-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('esrd_high', '2027-04-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('esrd_high', '2027-07-01', 0.332, 0.134, 0.332, 0.577, 0.10288)
            , ('frailty_dme', '2027-01-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('frailty_dme', '2027-04-01', 0.345, 0.0559, 0.345, 0.569, 0.10288)
            , ('frailty_dme', '2027-07-01', 0.332, 0.134, 0.332, 0.577, 0.10288)
            , ('one_date_mobility', '2027-01-01', 0.345, 0.0559, 0.345, 0.569, 0.12277)
            , ('one_date_mobility', '2027-04-01', 0.345, 0.0559, 0.345, 0.569, 0.12277)
            , ('one_date_mobility', '2027-07-01', 0.332, 0.134, 0.332, 0.594, 0.10288)
            , ('two_dates_mobility', '2027-01-01', 0.345, 0.0559, 0.345, 0.569, 0.12277)
            , ('two_dates_mobility', '2027-04-01', 0.345, 0.0559, 0.345, 0.569, 0.12277)
            , ('two_dates_mobility', '2027-07-01', 0.332, 0.134, 0.332, 0.577, 0.10288)
            , ('inpatient_mobility', '2027-01-01', 1.088, 0.0559, 1.088, 0.626, 0.10698)
            , ('inpatient_mobility', '2027-04-01', 1.088, 0.0559, 1.088, 0.626, 0.10698)
            , ('inpatient_mobility', '2027-07-01', 1.187, 0.134, 1.187, 0.634, 0.10698)
    ) as locks (
        person_id
        , check_date
        , v28_score
        , concurrent_score
        , ad_risk_score
        , esrd_risk_score
        , kim_frailty_score
    )

)

, mismatched as (

    select expected.person_id, expected.check_date
    from expected
    inner join {{ ref('high_needs__risk_score') }} as scores
        on scores.person_id = expected.person_id
        and scores.data_source = 'cclf'
        and scores.check_date = expected.check_date
    where abs(scores.v28_score - expected.v28_score) > 0.000001
        or abs(scores.concurrent_score - expected.concurrent_score) > 0.000001
        or abs(scores.ad_risk_score - expected.ad_risk_score) > 0.000001
        or abs(scores.esrd_risk_score - expected.esrd_risk_score) > 0.000001
        or abs(scores.kim_frailty_score - expected.kim_frailty_score) > 0.000001

)

, missing as (

    select
        checks.person_id
        , checks.check_date
    from {{ ref('high_needs__int_person_check') }} as checks
    left join {{ ref('high_needs__risk_score') }} as scores
        on scores.person_id = checks.person_id
        and scores.data_source = checks.data_source
        and scores.check_date = checks.check_date
    where scores.person_id is null

)

, missing_hcc as (

    select
        checks.person_id
        , checks.check_date
    from {{ ref('high_needs__int_person_check') }} as checks
    left join {{ ref('high_needs__risk_v28_hcc') }} as hcc
        on hcc.person_id = checks.person_id
        and hcc.data_source = checks.data_source
        and hcc.check_date = checks.check_date
        and hcc.hcc = 191
    where checks.person_id = 'inpatient_mobility'
        and hcc.hcc is null

)

select person_id, check_date from mismatched
union all
select person_id, check_date from missing
union all
select person_id, check_date from missing_hcc
