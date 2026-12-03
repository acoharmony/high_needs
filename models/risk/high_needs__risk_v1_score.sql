with flags as (

    select
        person_id
        , data_source
        , check_date
        , count(*) as hcc_count
    from {{ ref('high_needs__risk_v1_hcc') }}
    group by person_id, data_source, check_date

)

, people as (

    select
        demographics.person_id
        , demographics.data_source
        , demographics.check_date
        , demographics.age
        , demographics.demo_variable
        , coalesce(flags.hcc_count, 0) as hcc_count
    from {{ ref('high_needs__risk_demographics') }} as demographics
    left join flags
        on flags.person_id = demographics.person_id
        and flags.data_source = demographics.data_source
        and flags.check_date = demographics.check_date
    where demographics.age is not null
        and demographics.sex_code is not null

)

, terms as (

    select
        person_id
        , data_source
        , check_date
        , demo_variable as variable
    from people

    union

    select
        people.person_id
        , people.data_source
        , people.check_date
        , 'HCC' || cast(hcc.hcc as {{ dbt.type_string() }}) as variable
    from people
    inner join {{ ref('high_needs__risk_v1_hcc') }} as hcc
        on hcc.person_id = people.person_id
        and hcc.data_source = people.data_source
        and hcc.check_date = people.check_date

    union

    select
        people.person_id
        , people.data_source
        , people.check_date
        , 'LT65_HCC' || cast(hcc.hcc as {{ dbt.type_string() }}) as variable
    from people
    inner join {{ ref('high_needs__risk_v1_hcc') }} as hcc
        on hcc.person_id = people.person_id
        and hcc.data_source = people.data_source
        and hcc.check_date = people.check_date
    inner join {{ ref('high_needs__factor') }} as factors
        on factors.model = 'v1'
        and factors.lt65_hcc = hcc.hcc
    where people.age < 65

    union

    select
        person_id
        , data_source
        , check_date
        , case
            when hcc_count >= 15 then 'D15P'
            else 'D' || cast(hcc_count as {{ dbt.type_string() }})
        end as variable
    from people
    where hcc_count >= 5

)

select
    terms.person_id
    , terms.data_source
    , terms.check_date
    , sum(coalesce(factors.relative_factor, 0)) as concurrent_score
from terms
left join {{ ref('high_needs__factor') }} as factors
    on factors.model = 'v1'
    and factors.variable = terms.variable
    and factors.segment = 'all'
group by terms.person_id, terms.data_source, terms.check_date
