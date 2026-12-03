select
    demographics.person_id
    , demographics.data_source
    , demographics.check_date
    , v28.v28_score
    , concurrent.concurrent_score
    , case
        when v28.v28_score is null then concurrent.concurrent_score
        when concurrent.concurrent_score is null then v28.v28_score
        when v28.v28_score >= concurrent.concurrent_score then v28.v28_score
        else concurrent.concurrent_score
    end as ad_risk_score
    , esrd.esrd_risk_score
    , kim.kim_frailty_score
from {{ ref('high_needs__risk_demographics') }} as demographics
inner join {{ ref('high_needs__risk_v28_score') }} as v28
    on v28.person_id = demographics.person_id
    and v28.data_source = demographics.data_source
    and v28.check_date = demographics.check_date
inner join {{ ref('high_needs__risk_v1_score') }} as concurrent
    on concurrent.person_id = demographics.person_id
    and concurrent.data_source = demographics.data_source
    and concurrent.check_date = demographics.check_date
inner join {{ ref('high_needs__risk_esrd_score') }} as esrd
    on esrd.person_id = demographics.person_id
    and esrd.data_source = demographics.data_source
    and esrd.check_date = demographics.check_date
inner join {{ ref('high_needs__risk_kim_score') }} as kim
    on kim.person_id = demographics.person_id
    and kim.data_source = demographics.data_source
    and kim.check_date = demographics.check_date
where demographics.age is not null
    and demographics.sex_code is not null
