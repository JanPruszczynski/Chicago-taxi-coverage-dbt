-- agg_trips_area_hour: trips and pre-summed money and time per date, hour and pickup area.
-- The main table Power BI imports. Ratios (fare per trip, earnings per hour, tip rate) are built in DAX
-- from these sums, never by averaging averages.
-- Tip columns use trips that are both tip-measurable (card or mobile) and valid for economics.
SELECT
	trip_date,
	trip_year,
	trip_hour,
	pickup_area_number,
	COUNT(*) AS trips,
	COUNTIF(is_valid_for_economics) AS valid_trips,
	SUM(CASE WHEN is_valid_for_economics THEN fare END) AS valid_fare,
	SUM(CASE WHEN is_valid_for_economics THEN trip_seconds END) AS valid_seconds,
	COUNTIF(is_tip_measurable AND is_valid_for_economics) AS tip_trips,
	SUM(CASE WHEN is_tip_measurable AND is_valid_for_economics THEN fare END) AS tip_trip_fare,
	SUM(CASE WHEN is_tip_measurable AND is_valid_for_economics THEN tips END) AS tip_amount
	FROM {{ ref('fct_trips') }}
	GROUP BY trip_date, trip_year, trip_hour, pickup_area_number