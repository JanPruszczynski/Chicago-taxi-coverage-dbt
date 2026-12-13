-- dim_date: one row per valid day (239 in 2019, 239 in 2023), the denominator for per-day measures.
-- Built from the days present in fct_trips, so it follows the cleaning rules (matched months, broken days removed) automatically.
WITH valid_days AS (
	SELECT DISTINCT
		trip_date
		FROM {{ ref('fct_trips') }}
)
SELECT
	trip_date AS date_day,
	EXTRACT(YEAR FROM trip_date) AS year_number,
	EXTRACT(MONTH FROM trip_date) AS month_number,
	FORMAT_DATE('%B', trip_date) AS month_name,
	EXTRACT(DAYOFWEEK FROM trip_date) AS day_of_week_number,
	FORMAT_DATE('%A', trip_date) AS day_name,
	EXTRACT(DAYOFWEEK FROM trip_date) IN (1, 7) AS is_weekend
	FROM valid_days