select
    claim_id
    , claim_line_number
    , person_id
    , data_source
    , coalesce(claim_line_start_date, admission_date, claim_start_date) as service_date
    , coalesce(claim_line_end_date, discharge_date, claim_end_date, claim_line_start_date, admission_date, claim_start_date) as service_end_date
    , {{ high_needs_bill_prefix('bill_type_code') }} as bill_prefix
    , {{ high_needs_bill_frequency('bill_type_code') }} as bill_frequency
    , coalesce({{ high_needs_bill_prefix('bill_type_code') }} = '11', false) as is_inpatient
    , coalesce({{ high_needs_bill_prefix('bill_type_code') }} in ('21', '22', '23'), false) as is_snf
    , {{ high_needs_admit_type('admit_type_code') }} as admit_type_code
    , {{ high_needs_code('hcpcs_code') }} as hcpcs_code
    , paid_amount
    {% for i in range(1, 26) %}
    , {{ high_needs_code('diagnosis_code_' ~ i) }} as diagnosis_code_{{ i }}
    {% endfor %}
from {{ ref('core__medical_claim') }}
where person_id is not null
    and coalesce(claim_line_start_date, admission_date, claim_start_date) is not null
