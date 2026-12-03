with ccs as (

    select
        person_id
        , data_source
        , check_date
        , cc
    from {{ ref('high_needs__risk_condition_category') }}
    where model = 'v28'

)

, patched as (

    select
        person_id
        , data_source
        , check_date
        , cc
    from ccs
    where cc <> 223
        or exists (
            select 1
            from ccs as heart
            where heart.person_id = ccs.person_id
                and heart.data_source = ccs.data_source
                and heart.check_date = ccs.check_date
                and heart.cc in (221, 222, 224, 225, 226)
        )

)

, step_0 as (

    select distinct
        patched.person_id
        , patched.data_source
        , patched.check_date
        , patched.cc as hcc
    from patched
    inner join {{ ref('high_needs__factor') }} as factors
        on factors.model = 'v28'
        and factors.payment_hcc = patched.cc

)

{{ high_needs_hierarchy_ctes('v28') }}

select distinct
    person_id
    , data_source
    , check_date
    , hcc
from hierarchical
