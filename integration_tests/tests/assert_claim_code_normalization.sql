-- Bill-prefix padding, empty codes, SNF prefixes 22 and 23, and admit-type
-- normalization. These claims sit on feed_coverage and do not meet a criterion.
with claims as (

    select *
    from {{ ref('high_needs__stg_medical_claim') }}

)

, failures as (

    select 'padded_bill' as reason
    where not exists (
        select 1
        from claims
        where claim_id = 'pad-1'
            and bill_prefix = '11'
            and is_inpatient
            and not is_snf
            and admit_type_code = '3'
    )

    union all

    select 'empty_bill'
    where not exists (
        select 1
        from claims
        where claim_id = 'empty-1'
            and bill_prefix is null
            and admit_type_code is null
            and not is_inpatient
            and not is_snf
    )

    union all

    select 'snf_22'
    where not exists (
        select 1
        from claims
        where claim_id = 'snf-22'
            and bill_prefix = '22'
            and is_snf
            and not is_inpatient
            and admit_type_code = '3'
    )

    union all

    select 'snf_23'
    where not exists (
        select 1
        from claims
        where claim_id = 'snf-23'
            and bill_prefix = '23'
            and is_snf
            and not is_inpatient
            and admit_type_code = '3'
    )

)

select reason
from failures
