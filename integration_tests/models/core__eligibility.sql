{% set people = [
    'inpatient_mobility',
    'two_dates_mobility',
    'one_date_mobility',
    'frailty_dme',
    'snf_50',
    'snf_10',
    'unplanned_two',
    'high_risk',
    'esrd_high',
    'kim',
    'kim_below',
    'july_only',
    'feed_coverage'
] %}

{% for person in people %}
select
    '{{ person }}' as person_id
    , 'mbi-{{ person }}' as member_id
    , 'cclf' as data_source
    , cast('2026-01-01' as date) as enrollment_start_date
    , cast('2027-12-31' as date) as enrollment_end_date
    {#- Status 11, 21, and 31, plus original reason 2 and 3, are the ESRD signals.
       They sit on people whose other criteria do not depend on this flag. -#}
    , {% if person == 'esrd_high' %}'11'{% elif person == 'frailty_dme' %}'21'{% elif person == 'snf_10' %}'31'{% else %}'10'{% endif %} as medicare_status_code
    , {% if person == 'one_date_mobility' %}'2'{% elif person == 'kim_below' %}'3'{% else %}'0'{% endif %} as original_reason_entitlement_code
    , 'male' as gender
    , cast('1962-06-01' as date) as birth_date
    , cast(null as varchar) as dual_status_code
{% if not loop.last %}
union all
{% endif %}
{% endfor %}
