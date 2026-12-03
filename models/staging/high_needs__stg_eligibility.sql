select
    person_id
    , member_id
    , data_source
    , enrollment_start_date
    , enrollment_end_date
    , trim(cast(medicare_status_code as {{ dbt.type_string() }})) as medicare_status_code
    , trim(cast(original_reason_entitlement_code as {{ dbt.type_string() }})) as original_reason_entitlement_code
from {{ ref('core__eligibility') }}
where person_id is not null
    and enrollment_start_date is not null
    and enrollment_end_date is not null
