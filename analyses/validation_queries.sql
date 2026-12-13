-- validation_queries.sql
-- Independent checks of the Power BI numbers, run by hand in the BigQuery console against the
-- production dataset `analytics` (built by the dbt job). dbt compiles files in analyses/ but never runs them.
-- Each query says what it checks and the result to expect. The expected values are the Power BI results;
-- every query below returned them exactly.
-- To use in another project, replace lucky-wonder-509711-c4 with your project ID.
-- Run in any order. All read only the small summary tables except Q3b (one column of fct_trips, about 120 MB).


-- Q1. Trips and valid days per year.
-- Expected: 2019 10,980,680 trips, 239 days, 45,944.3 a day; 2023 4,291,532 trips, 239 days, 17,956.2 a day.
SELECT
	trip_year,
	SUM(trips) AS trips,
	COUNT(DISTINCT trip_date) AS valid_days,
	ROUND(SUM(trips) / COUNT(DISTINCT trip_date), 1) AS trips_per_day
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
	GROUP BY trip_year
	ORDER BY trip_year;


-- Q2. Pickups per 1,000 residents per day, all of Chicago (trips with no recorded pickup area excluded).
-- Expected: 2019 16.01, 2023 6.50.
WITH known_area_trips AS (
	SELECT
		trip_year,
		SUM(trips) AS trips
		FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
		WHERE pickup_area_number <> 0
		GROUP BY trip_year
),
city_population AS (
	SELECT
		SUM(total_population) AS total_population
		FROM `lucky-wonder-509711-c4.analytics.dim_community_area`
)
SELECT
	k.trip_year,
	ROUND(k.trips / 239 / c.total_population * 1000, 2) AS pickups_per_1000
	FROM known_area_trips AS k
	CROSS JOIN city_population AS c
	ORDER BY k.trip_year;


-- Q3a. Active taxis per year from the summary table.
-- Expected: 2019 5,447; 2023 3,226.
SELECT
	trip_year,
	active_taxis
	FROM `lucky-wonder-509711-c4.analytics.agg_taxis_year`
	ORDER BY trip_year;

-- Q3b. The same, counted straight from the fact table.
-- Expected: the same two numbers.
SELECT
	trip_year,
	COUNT(DISTINCT taxi_key) AS active_taxis
	FROM `lucky-wonder-509711-c4.analytics.fct_trips`
	GROUP BY trip_year
	ORDER BY trip_year;


-- Q4. Trip economics per year (valid trips; tips on card and mobile trips only).
-- Expected: 2019 $14.43, 14.7 min, $58.93 an hour, 22.42%; 2023 $22.28, 20.4 min, $65.53 an hour, 21.87%.
SELECT
	trip_year,
	ROUND(SUM(valid_fare) / SUM(valid_trips), 2) AS fare_per_trip,
	ROUND(SUM(valid_seconds) / SUM(valid_trips) / 60, 1) AS minutes_per_trip,
	ROUND(SUM(valid_fare) / SUM(valid_seconds) * 3600, 2) AS fare_per_hour,
	ROUND(SUM(tip_amount) / SUM(tip_trip_fare) * 100, 2) AS tip_rate_pct
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
	GROUP BY trip_year
	ORDER BY trip_year;


-- Q5. Share of trips with no recorded pickup area (area 0).
-- Expected: 2019 7.7%, 2023 4.2%.
SELECT
	trip_year,
	ROUND(SUM(CASE WHEN pickup_area_number = 0 THEN trips ELSE 0 END) / SUM(trips) * 100, 1) AS unknown_area_pct
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
	GROUP BY trip_year
	ORDER BY trip_year;


-- Q6a. The three busiest pickup areas in 2023.
-- Expected: 8 NEAR NORTH SIDE, 76 OHARE, 32 LOOP.
SELECT
	t.pickup_area_number,
	d.community_name,
	SUM(t.trips) AS trips_2023
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour` AS t
	JOIN `lucky-wonder-509711-c4.analytics.dim_community_area` AS d
		ON t.pickup_area_number = d.area_number
	WHERE t.trip_year = 2023
		AND t.pickup_area_number <> 0
	GROUP BY t.pickup_area_number, d.community_name
	ORDER BY trips_2023 DESC
	LIMIT 3;

-- Q6b. Their share of all pickups (the denominator includes trips with no recorded area).
-- Expected: 2019 64.5%, 2023 57.9%.
SELECT
	trip_year,
	ROUND(SUM(CASE WHEN pickup_area_number IN (8, 32, 76) THEN trips ELSE 0 END) / SUM(trips) * 100, 1) AS top3_share_pct
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
	GROUP BY trip_year
	ORDER BY trip_year;


-- Q7. One area end to end: the Loop (area 32), pickups per 1,000 residents per day and active taxis.
-- Expected: 2019 316.2, 2023 75.9 (change -76.0%); active taxis 4,986 and 2,914.
WITH loop_trips AS (
	SELECT
		trip_year,
		SUM(trips) AS trips
		FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
		WHERE pickup_area_number = 32
		GROUP BY trip_year
)
SELECT
	l.trip_year,
	ROUND(l.trips / 239 / d.total_population * 1000, 1) AS pickups_per_1000,
	x.active_taxis
	FROM loop_trips AS l
	JOIN `lucky-wonder-509711-c4.analytics.dim_community_area` AS d
		ON d.area_number = 32
	JOIN `lucky-wonder-509711-c4.analytics.agg_taxis_area_year` AS x
		ON x.pickup_area_number = 32
		AND x.trip_year = l.trip_year
	ORDER BY l.trip_year;


-- Q8. Areas with more pickups per resident in 2023 than in 2019.
-- Population is the same in both years, so this is the same as more trips per valid day.
-- Expected: 41 of 77.
WITH area_years AS (
	SELECT
		pickup_area_number,
		SUM(CASE WHEN trip_year = 2019 THEN trips ELSE 0 END) AS trips_2019,
		SUM(CASE WHEN trip_year = 2023 THEN trips ELSE 0 END) AS trips_2023
		FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
		WHERE pickup_area_number <> 0
		GROUP BY pickup_area_number
)
SELECT
	COUNTIF(trips_2023 > trips_2019) AS areas_higher,
	COUNT(*) AS areas
	FROM area_years;


-- Q9. Fare per hour with a passenger in 2023 for the least and the most served areas.
-- Least served = under 1 pickup per 1,000 residents a day. Expected: 32 areas, $60.14.
-- Change the last line to >= 10 for the most served. Expected: 7 areas, $65.81.
WITH area_2023 AS (
	SELECT
		pickup_area_number,
		SUM(trips) AS trips,
		SUM(valid_fare) AS valid_fare,
		SUM(valid_seconds) AS valid_seconds
		FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour`
		WHERE trip_year = 2023
			AND pickup_area_number <> 0
		GROUP BY pickup_area_number
)
SELECT
	COUNT(*) AS areas,
	ROUND(SUM(a.valid_fare) / SUM(a.valid_seconds) * 3600, 2) AS fare_per_hour
	FROM area_2023 AS a
	JOIN `lucky-wonder-509711-c4.analytics.dim_community_area` AS d
		ON a.pickup_area_number = d.area_number
	WHERE a.trips / 239 / d.total_population * 1000 < 1;


-- Q10. Areas where the 2023 tip rate rests on few card and mobile trips.
-- Expected: 7 areas under 30 tip-measurable trips; Riverdale has 1.
SELECT
	d.community_name,
	SUM(t.tip_trips) AS tip_trips_2023,
	SUM(t.valid_trips) AS valid_trips_2023
	FROM `lucky-wonder-509711-c4.analytics.agg_trips_area_hour` AS t
	JOIN `lucky-wonder-509711-c4.analytics.dim_community_area` AS d
		ON t.pickup_area_number = d.area_number
	WHERE t.trip_year = 2023
		AND t.pickup_area_number <> 0
	GROUP BY d.community_name
	HAVING SUM(t.tip_trips) < 30
	ORDER BY tip_trips_2023;
