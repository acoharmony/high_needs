with lines as (

    select
        'ip-1' as claim_id
        , 'inpatient_mobility' as person_id
        , cast('2026-06-15' as date) as service_date
        , cast('2026-06-18' as date) as service_end_date
        , '1' as admit_type_code
        , '111' as bill_type_code
        , cast(null as varchar) as hcpcs_code
        , 'G80.0' as diagnosis_code_1
    union all
    select 'td-1', 'two_dates_mobility', cast('2026-03-01' as date), cast('2026-03-01' as date), null, null, null, 'I50.84'
    union all
    select 'td-2', 'two_dates_mobility', cast('2026-04-01' as date), cast('2026-04-01' as date), null, null, null, 'I50.84'
    union all
    select 'od-1', 'one_date_mobility', cast('2026-03-02' as date), cast('2026-03-02' as date), null, null, null, 'I50.84'
    union all
    select 'fr-1', 'frailty_dme', cast('2024-06-01' as date), cast('2024-06-01' as date), null, null, 'E0250', null
    union all
    select 'snf-50', 'snf_50', cast('2026-06-01' as date), cast('2026-07-20' as date), '1', '211', null, null
    union all
    select 'snf-10', 'snf_10', cast('2026-08-01' as date), cast('2026-08-10' as date), '1', '211', null, null
    union all
    select 'up-1', 'unplanned_two', cast('2026-01-10' as date), cast('2026-01-12' as date), '1', '111', null, null
    union all
    select 'up-2', 'unplanned_two', cast('2026-02-10' as date), cast('2026-02-12' as date), '1', '111', null, null
    union all
    select 'up-3', 'unplanned_two', cast('2026-03-10' as date), cast('2026-03-12' as date), '3', '111', null, null
    union all
    select 'up-4', 'unplanned_two', cast('2026-04-10' as date), cast('2026-04-12' as date), null, '111', null, null
    union all
    select 'jul-1', 'july_only', cast('2027-03-01' as date), cast('2027-03-04' as date), '1', '111', null, 'G35'
    union all
    select 'feed-1', 'feed_coverage', cast('2027-04-30' as date), cast('2027-04-30' as date), null, null, null, null
    union all
    select 'pad-1', 'feed_coverage', cast('2026-05-01' as date), cast('2026-05-01' as date), '03', '0111', null, null
    union all
    select 'empty-1', 'feed_coverage', cast('2026-05-02' as date), cast('2026-05-02' as date), '', '', null, null
    union all
    select 'snf-22', 'feed_coverage', cast('2026-05-03' as date), cast('2026-05-03' as date), '003', '221', null, null
    union all
    select 'snf-23', 'feed_coverage', cast('2026-05-04' as date), cast('2026-05-04' as date), '3', '231', null, null

)

select
    claim_id
    , 1 as claim_line_number
    , person_id
    , 'cclf' as data_source
    , service_date as claim_start_date
    , service_end_date as claim_end_date
    , service_date as claim_line_start_date
    , service_end_date as claim_line_end_date
    , service_date as admission_date
    , service_end_date as discharge_date
    , admit_type_code
    , bill_type_code
    , hcpcs_code
    , cast(100 as double) as paid_amount
    , diagnosis_code_1
    {% for i in range(2, 26) %}
    , cast(null as varchar) as diagnosis_code_{{ i }}
    {% endfor %}
from lines
