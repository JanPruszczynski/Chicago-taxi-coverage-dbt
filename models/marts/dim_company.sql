-- dim_company: one row per cleaned company name, from the company_mapping seed (rule R8).
SELECT DISTINCT
	company_clean AS company_name,
	company_type
	FROM {{ ref('company_mapping') }}
    