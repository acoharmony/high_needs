{% set py = var('high_needs_performance_year') | int %}

select
    person_id
    , data_source
    , max(member_id) as member_id
from {{ ref('high_needs__stg_eligibility') }}
where enrollment_start_date <= cast('{{ py }}-12-31' as date)
    and enrollment_end_date >= cast('{{ py }}-01-01' as date)
group by
    person_id
    , data_source
