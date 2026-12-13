-- stg_trips: one row per trip, matched months of 2019 and 2023, broken days removed.
-- Rules R1 to R3 (dedup, period, broken days) and the two flags R4/R7 (is_valid_for_economics, is_tip_measurable).
WITH deduplicated AS (
	SELECT DISTINCT
		trip_key,
		taxi_key,
		trip_start_timestamp,
		trip_seconds,
		trip_miles,
		pickup_community_area,
		dropoff_community_area,
		fare,
		tips,
		payment_type,
		company
		FROM {{ source('chicago_taxi_raw', 'taxi_trips_2019_2023') }}
		WHERE EXTRACT(YEAR FROM trip_start_timestamp) IN (2019, 2023)
			AND EXTRACT(MONTH FROM trip_start_timestamp) IN (1, 2, 3, 4, 5, 6, 8, 9)
			AND DATE(trip_start_timestamp) NOT IN (DATE '2019-06-29', DATE '2019-06-30', DATE '2019-09-30', DATE '2023-03-31', DATE '2023-06-30', DATE '2023-09-30')
)
SELECT
	trip_key,
	taxi_key,
	trip_start_timestamp,
	DATE(trip_start_timestamp) AS trip_date,
	EXTRACT(YEAR FROM trip_start_timestamp) AS trip_year,
	trip_seconds,
	trip_miles,
	pickup_community_area AS pickup_area_number,
	dropoff_community_area AS dropoff_area_number,
	fare,
	tips,
	payment_type,
	company AS company_raw,
	CASE
		WHEN fare IS NULL OR fare = 0 THEN FALSE
		WHEN trip_seconds IS NULL OR trip_seconds = 0 OR trip_seconds > 14400 THEN FALSE
		WHEN fare > 250 THEN FALSE
		WHEN trip_miles > 100 THEN FALSE
		WHEN payment_type IN ('No Charge', 'Dispute') THEN FALSE
		ELSE TRUE
	END AS is_valid_for_economics,
	payment_type IN ('Credit Card', 'Mobile') AS is_tip_measurable
	FROM deduplicated