{% macro high_needs_code(column) %}
upper(replace(replace(trim(cast({{ column }} as {{ dbt.type_string() }})), '.', ''), ' ', ''))
{% endmacro %}


{% macro high_needs_bill_prefix(column) %}
{#-
  CCLF builds Tuva bill_type_code as facility type + classification + frequency
  (three characters). A four-character value with a leading zero is the same
  code padded. The first two significant digits are the bill type prefix.
-#}
case
    when {{ column }} is null or trim(cast({{ column }} as {{ dbt.type_string() }})) = '' then null
    when length(trim(cast({{ column }} as {{ dbt.type_string() }}))) >= 4
        and substring(trim(cast({{ column }} as {{ dbt.type_string() }})), 1, 1) = '0'
        then substring(trim(cast({{ column }} as {{ dbt.type_string() }})), 2, 2)
    else substring(trim(cast({{ column }} as {{ dbt.type_string() }})), 1, 2)
end
{% endmacro %}


{% macro high_needs_bill_frequency(column) %}
{#- The third significant digit. Frequency 8 voids the claim. -#}
case
    when {{ high_needs_bill_prefix(column) }} is null then null
    else nullif(substring(ltrim(regexp_replace(trim(cast({{ column }} as {{ dbt.type_string() }})), '[^0-9]', ''), '0'), 3, 1), '')
end
{% endmacro %}


{% macro high_needs_age(birth_date, as_of) %}
case
    when {{ birth_date }} is null or {{ as_of }} is null then null
    else {{ dbt.datediff(birth_date, as_of, 'year') }}
        - case
            when extract(month from {{ as_of }}) < extract(month from {{ birth_date }})
                or (
                    extract(month from {{ as_of }}) = extract(month from {{ birth_date }})
                    and extract(day from {{ as_of }}) < extract(day from {{ birth_date }})
                )
            then 1
            else 0
        end
end
{% endmacro %}


{% macro high_needs_age_band(age) %}
case
    when {{ age }} <= 34 then '0_34'
    when {{ age }} <= 44 then '35_44'
    when {{ age }} <= 54 then '45_54'
    when {{ age }} <= 59 then '55_59'
    when {{ age }} <= 64 then '60_64'
    when {{ age }} <= 69 then '65_69'
    when {{ age }} <= 74 then '70_74'
    when {{ age }} <= 79 then '75_79'
    when {{ age }} <= 84 then '80_84'
    when {{ age }} <= 89 then '85_89'
    when {{ age }} <= 94 then '90_94'
    else '95_GT'
end
{% endmacro %}


{% macro high_needs_admit_type(column) %}
case
    when {{ column }} is null or trim(cast({{ column }} as {{ dbt.type_string() }})) = '' then null
    when trim(cast({{ column }} as {{ dbt.type_string() }})) in ('3', '03', '003') then '3'
    else trim(cast({{ column }} as {{ dbt.type_string() }}))
end
{% endmacro %}
