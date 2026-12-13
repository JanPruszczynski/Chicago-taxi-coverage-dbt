-- dim_community_area: the 77 community areas with population, plus an unknown member (area 0)
-- for trips without a recorded pickup area (rule R9).
WITH areas AS (
	SELECT
		a.area_number,
		a.community_name,
		p.total_population
		FROM {{ ref('community_areas') }} AS a
		LEFT JOIN {{ ref('community_population') }} AS p
			ON a.community_name = p.community_name
)
SELECT
	area_number,
	community_name,
	total_population
	FROM areas
UNION ALL
SELECT
	0 AS area_number,
	'UNKNOWN AREA' AS community_name,
	CAST(NULL AS INT64) AS total_population