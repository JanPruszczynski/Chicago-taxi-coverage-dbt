-- Fails if the summary table's trip or valid-trip totals per year differ from fct_trips.
-- Returns one row per mismatching year; zero rows means the summary is complete.
WITH fct_totals AS (
	SELECT
		trip_year,
		COUNT(*) AS fct_trips,
		COUNTIF(is_valid_for_economics) AS fct_valid_trips
		FROM {{ ref('fct_trips') }}
		GROUP BY trip_year
),
agg_totals AS (
	SELECT
		trip_year,
		SUM(trips) AS agg_trips,
		SUM(valid_trips) AS agg_valid_trips
		FROM {{ ref('agg_trips_area_hour') }}
		GROUP BY trip_year
)
SELECT
	f.trip_year,
	f.fct_trips,
	a.agg_trips,
	f.fct_valid_trips,
	a.agg_valid_trips
	FROM fct_totals AS f
	LEFT JOIN agg_totals AS a
		ON f.trip_year = a.trip_year
	WHERE a.agg_trips IS NULL
		OR f.fct_trips <> a.agg_trips
		OR f.fct_valid_trips <> a.agg_valid_trips