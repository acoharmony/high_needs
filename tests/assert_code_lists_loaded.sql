select 'mobility' as code_list
from {{ ref('high_needs__mobility_icd10') }}
having count(*) < 600

union all

select 'frailty' as code_list
from {{ ref('high_needs__frailty_hcpcs') }}
having count(*) < 60
