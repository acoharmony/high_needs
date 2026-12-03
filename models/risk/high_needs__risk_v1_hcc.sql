with step_0 as (

    select distinct
        categories.person_id
        , categories.data_source
        , categories.check_date
        , categories.cc as hcc
    from {{ ref('high_needs__risk_condition_category') }} as categories
    inner join {{ ref('high_needs__factor') }} as factors
        on factors.model = 'v1'
        and factors.payment_hcc = categories.cc
    where categories.model = 'v24'

)

{{ high_needs_hierarchy_ctes('v1') }}

select distinct
    person_id
    , data_source
    , check_date
    , hcc
from hierarchical
