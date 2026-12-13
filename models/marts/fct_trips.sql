-- fct_trips: one row per trip, the fact table of the star schema.
-- Built on stg_trips. Adds the cleaned company name (rule R8), the unknown-area member 0 (rule R9)
-- and the start hour for time-of-day analysis. Timestamps are Chicago local time (checked).
SELECT
	t.trip_key,
	t.taxi_key,
	t.trip_date,
	t.trip_year,
	EXTRACT(HOUR FROM t.trip_start_timestamp) AS trip_hour,
	CASE
		WHEN t.pickup_area_number IS NULL THEN 0
		ELSE t.pickup_area_number
	END AS pickup_area_number,
	CASE
		WHEN t.dropoff_area_number IS NULL THEN 0
		ELSE t.dropoff_area_number
	END AS dropoff_area_number,
	m.company_clean AS company_name,
	t.payment_type,
	t.trip_seconds,
	t.trip_miles,
	t.fare,
	t.tips,
	t.is_valid_for_economics,
	t.is_tip_measurable
	FROM {{ ref('stg_trips') }} AS t
	LEFT JOIN {{ ref('company_mapping') }} AS m
		ON t.company_raw = m.company_raw