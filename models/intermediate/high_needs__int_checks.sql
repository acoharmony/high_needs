{% set py = var('high_needs_performance_year') | int %}
{% set alignment = var('high_needs_alignment_month') | int %}

with quarters as (

    select cast('{{ py }}-01-01' as date) as check_date, 1 as check_month
    union all
    select cast('{{ py }}-04-01' as date) as check_date, 4 as check_month
    union all
    select cast('{{ py }}-07-01' as date) as check_date, 7 as check_month
    union all
    select cast('{{ py }}-10-01' as date) as check_date, 10 as check_month

)

, eligible as (

    select
        check_date
        , check_month
        , case
            when check_month = {{ alignment }} then 'alignment_effective_check'
            else 'observed_quarterly_check'
          end as check_basis
    from quarters
    where check_month >= {{ alignment }}

)

, windows as (

    select
        check_date
        , check_month
        , check_basis
        , {{ dbt.dateadd('day', -1, dbt.date_trunc('month', dbt.dateadd('month', -2, 'check_date'))) }} as lookback_end
    from eligible

)

, bounded as (

    select
        check_date
        , check_month
        , check_basis
        , lookback_end
        , {{ dbt.dateadd('day', 1, dbt.dateadd('month', -12, 'lookback_end')) }} as lookback_start_12
        , {{ dbt.dateadd('day', 1, dbt.dateadd('month', -60, 'lookback_end')) }} as lookback_start_60
    from windows

)

, sources as (

    select distinct data_source
    from {{ ref('high_needs__stg_eligibility') }}
    where enrollment_start_date <= cast('{{ py }}-12-31' as date)
        and enrollment_end_date >= cast('{{ py }}-01-01' as date)

)

, coverage as (

    select
        data_source
        , max(service_date) as latest_service_date
    from {{ ref('high_needs__stg_medical_claim') }}
    group by data_source

)

select
    sources.data_source
    , bounded.check_date
    , bounded.check_month
    , bounded.check_basis
    , bounded.lookback_start_12
    , bounded.lookback_start_60
    , bounded.lookback_end
    , {{ py }} as performance_year
from sources
cross join bounded
left join coverage
    on coverage.data_source = sources.data_source
where bounded.check_basis = 'alignment_effective_check'
    or (
        coverage.latest_service_date is not null
        and coverage.latest_service_date >= bounded.lookback_end
    )
