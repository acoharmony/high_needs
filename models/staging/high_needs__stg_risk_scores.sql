{% set override = var('high_needs_risk_scores_override', none) %}

{% if override is not none %}

select
    person_id
    , data_source
    , cast(check_date as date) as check_date
    , cast(ad_risk_score as {{ dbt.type_float() }}) as ad_risk_score
    , cast(esrd_risk_score as {{ dbt.type_float() }}) as esrd_risk_score
    , cast(kim_frailty_score as {{ dbt.type_float() }}) as kim_frailty_score
from {{ override }}

{% else %}

select
    person_id
    , data_source
    , check_date
    , ad_risk_score
    , esrd_risk_score
    , kim_frailty_score
from {{ ref('high_needs__risk_score') }}

{% endif %}
