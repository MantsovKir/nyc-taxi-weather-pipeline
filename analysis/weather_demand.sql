-- Descriptive trip-volume comparisons, January 2025 through May 2026.
-- Run SELECT statements individually in ClickHouse (database: nyc_taxi).
-- Wet: precipitation > 0 (includes snow); dry: precipitation = 0.
-- Comparisons use valid trips, exclude hours without taxi records and NULL
-- precipitation. Counts measure observed trips, not unmet demand.
-- Day-type/hour comparisons do not adjust for month, holidays, or weather severity.

-- 1. Overall coverage and counts.
SELECT
    min(analysis_hour) AS first_hour,
    max(analysis_hour) AS last_hour,
    count() AS weather_hours,
    countIf(has_taxi_records = 0) AS hours_without_taxi,
    sum(total_trip_records) AS total_trips,
    sum(valid_trip_count) AS valid_trips
FROM nyc_taxi.mart_taxi_weather_hourly;

-- 2. Identify weather hours without taxi records.
SELECT analysis_hour, precipitation, rain, snowfall
FROM nyc_taxi.mart_taxi_weather_hourly
WHERE has_taxi_records = 0
ORDER BY analysis_hour;

-- 3. Unadjusted wet/dry hourly averages.
SELECT
    if(precipitation > 0, 'Wet', 'Dry') AS weather_group,
    count() AS hours,
    sum(valid_trip_count) AS valid_trips,
    round(avg(valid_trip_count), 2) AS avg_trips_per_hour
FROM nyc_taxi.mart_taxi_weather_hourly
WHERE has_taxi_records = 1
  AND precipitation IS NOT NULL
GROUP BY weather_group
ORDER BY weather_group;

-- 4. Wet/dry comparisons within each day type and clock hour.
SELECT
    if(is_weekend = 1, 'Weekend', 'Weekday') AS day_type,
    hour_of_day,
    countIf(precipitation > 0) AS wet_hours,
    countIf(precipitation = 0) AS dry_hours,
    round(avgIf(valid_trip_count, precipitation > 0), 2) AS wet_avg_trips,
    round(avgIf(valid_trip_count, precipitation = 0), 2) AS dry_avg_trips,
    round(100.0 * (
        avgIf(valid_trip_count, precipitation > 0)
        / nullIf(avgIf(valid_trip_count, precipitation = 0), 0) - 1
    ), 2) AS difference_pct
FROM nyc_taxi.mart_taxi_weather_hourly
WHERE has_taxi_records = 1
  AND precipitation IS NOT NULL
GROUP BY is_weekend, hour_of_day
ORDER BY day_type, hour_of_day;

-- 5. Three busiest clock hours per day type, independent of weather.
SELECT
    if(is_weekend = 1, 'Weekend', 'Weekday') AS day_type,
    hour_of_day,
    count() AS hours,
    round(avg(valid_trip_count), 2) AS avg_valid_trips
FROM nyc_taxi.mart_taxi_weather_hourly
WHERE has_taxi_records = 1
GROUP BY is_weekend, hour_of_day
ORDER BY day_type, avg_valid_trips DESC
LIMIT 3 BY day_type;
