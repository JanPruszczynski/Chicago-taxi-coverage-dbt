-- 01_extract_raw_trips.sql
-- One-off extract, run by hand in the BigQuery console on 2026-12-12. Not run by dbt.
-- Copies 2019 to 2023 trips from the Chicago taxi public dataset into this project,
-- because the public table is not partitioned: every query on it reads all 212M rows.
-- After this extract, nothing reads the public table again; dbt reads the copy as a source.
-- Long text IDs (unique_key, taxi_id) are replaced by FARM_FINGERPRINT integers to fit the
-- BigQuery sandbox's 10 GB storage limit (result: 3.62 GB instead of an estimated 8 to 9 GB).
-- Cost when run: about 56 GB read. Result: 29,228,209 rows.
-- To rebuild the project in another BigQuery project: create a dataset chicago_taxi_raw
-- (location US), replace the project ID below, and run this once.
CREATE TABLE `lucky-wonder-509711-c4.chicago_taxi_raw.taxi_trips_2019_2023` AS
SELECT
	FARM_FINGERPRINT(unique_key) AS trip_key,
	FARM_FINGERPRINT(taxi_id) AS taxi_key,
	trip_start_timestamp,
	trip_end_timestamp,
	trip_seconds,
	trip_miles,
	pickup_community_area,
	dropoff_community_area,
	fare,
	tips,
	tolls,
	extras,
	trip_total,
	payment_type,
	company
	FROM `bigquery-public-data.chicago_taxi_trips.taxi_trips`
	WHERE trip_start_timestamp >= TIMESTAMP '2019-01-01'
		AND trip_start_timestamp < TIMESTAMP '2024-01-01';