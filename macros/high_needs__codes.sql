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


{% macro high_needs_admit_type(column) %}
case
    when {{ column }} is null or trim(cast({{ column }} as {{ dbt.type_string() }})) = '' then null
    when trim(cast({{ column }} as {{ dbt.type_string() }})) in ('3', '03', '003') then '3'
    else trim(cast({{ column }} as {{ dbt.type_string() }}))
end
{% endmacro %}
