select
    person_id
    , data_source
    , cast(check_date as date) as check_date
    , ad_risk_score
    , esrd_risk_score
    , kim_frailty_score
from {{ ref('high_needs__risk_score_input') }}
where row_kind = 'sample'
