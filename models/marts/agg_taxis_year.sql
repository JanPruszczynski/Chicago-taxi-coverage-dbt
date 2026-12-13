-- agg_taxis_year: distinct taxis active anywhere in the city, per year.
SELECT
	trip_year,
	COUNT(DISTINCT taxi_key) AS active_taxis
	FROM {{ ref('fct_trips') }}
	GROUP BY trip_year