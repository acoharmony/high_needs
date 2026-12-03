select
    population.person_id
    , population.member_id
    , population.data_source
    , checks.check_date
    , checks.check_basis
    , checks.lookback_start_12
    , checks.lookback_start_60
    , checks.lookback_end
    , checks.performance_year
from {{ ref('high_needs__int_population') }} as population
inner join {{ ref('high_needs__int_checks') }} as checks
    on checks.data_source = population.data_source
