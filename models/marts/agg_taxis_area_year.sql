-- agg_taxis_area_year: distinct taxis that made at least one pickup in each area, per year.
-- Distinct counts cannot be summed across areas; use agg_taxis_year for city totals.
SELECT
	trip_year,
	pickup_area_number,
	COUNT(DISTINCT taxi_key) AS active_taxis
	FROM {{ ref('fct_trips') }}
	GROUP BY trip_year, pickup_area_number