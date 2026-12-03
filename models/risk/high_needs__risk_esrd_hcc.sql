with step_0 as (

    select distinct
        person_id
        , data_source
        , check_date
        , cc as hcc
    from {{ ref('high_needs__risk_condition_category') }}
    where model = 'esrd'
        and cc not in (134, 135, 136, 137, 138)

)

{{ high_needs_hierarchy_ctes('esrd') }}

select distinct
    person_id
    , data_source
    , check_date
    , hcc
from hierarchical
