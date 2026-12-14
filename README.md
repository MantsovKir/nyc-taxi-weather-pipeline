# NYC Taxi & Weather Analytics

A pipeline and Power BI report combining NYC Yellow Taxi trips with hourly weather to explore trip volume, routes, and data quality.

![Routes and Weather dashboard page](docs/screenshots/routes-and-weather.png)

*Preview: January 2025, 15:00 pickup hour, Central Park pickup zone.*

**January 2025–May 2026 · 67.7 million raw records · 62.2 million valid trips**  
**Stack:** Python · Sling · ClickHouse · dbt · Power BI

**Start here:** [Dashboard PDF](docs/NYC_Taxi_Weather_Dashboard.pdf) · [Power BI file](powerbi/NYC_Taxi_Weather_Dashboard.pbix) · [dbt models](dbt/models) · [Analysis SQL](analysis/weather_demand.sql)

## Selected findings

- **Wet hours averaged 9.9% more valid trips:** 5,450 per hour versus 4,960 in dry hours, across 1,698 wet and 10,684 dry hours.
- **The pattern differs by day type and hour:** at 19:00, wet-hour averages were 11.13% higher on weekdays and 2.06% higher on weekends. Weekday wet-hour averages were higher in all 24 clock-hour groups; weekend differences varied in direction.
- **18:00 had the highest average valid trip count** on both weekdays (8,221 trips per hour) and weekends (7,682).

Wet means hourly precipitation above zero, including snow. These are descriptive comparisons of recorded valid trips, not a causal estimate of weather's effect or a measure of unmet demand. The comparisons by day type and clock hour do not adjust for season or holidays. [Queries and definitions](analysis/weather_demand.sql) reproduce the full-period findings.

## Power BI report

| Page | What it shows |
|---|---|
| **Taxi Overview** | Trip volume, quality indicators, and date and validity filters. |
| **Routes and Weather** | Pickup/dropoff zones, top destinations, and trips by hour. |
| **Weather & Demand** | Daily trips and precipitation, plus wet/dry comparisons by hour and day type. |

The [PDF](docs/NYC_Taxi_Weather_Dashboard.pdf) provides a three-page preview. Open the [PBIX](powerbi/NYC_Taxi_Weather_Dashboard.pbix) in Power BI Desktop to inspect the model and measures; data refresh requires the local ClickHouse database. The screenshots below use January–June 2025 filters, while the findings above cover the full dataset.

### Taxi Overview

![Taxi Overview dashboard page](docs/screenshots/taxi-overview.png)

### Weather & Demand

![Weather and Demand dashboard page](docs/screenshots/weather-and-demand.png)

<details>
<summary><strong>Technical details and reproduction</strong></summary>

## Architecture

```mermaid
flowchart TD
    T[NYC TLC taxi trips] --> P[Python downloads]
    W[Open-Meteo weather] --> P
    P --> S[Sling]
    S --> R[ClickHouse raw tables]
    R --> D[dbt staging and intermediate]
    D --> C[Citywide hourly mart]
    D --> Z[Hourly routes mart]
    C --> BI[Power BI Desktop report]
    Z --> BI
```

Docker Compose runs ClickHouse with persistent storage. `uv` manages the Python environment. Staging and intermediate dbt models are views; both analytical marts are ClickHouse `MergeTree` tables.

The taxi zone lookup is loaded as a dbt seed. The routes mart joins it twice: once for the pickup zone and once for the dropoff zone.

## Data layers

| Relation | Grain | Purpose |
|---|---|---|
| `raw_taxi_trips` | One source taxi record | Taxi Parquet records loaded by Sling, including ingestion metadata. |
| `raw_weather` | One monthly JSON payload | Open-Meteo hourly arrays loaded by Sling. |
| `taxi_zone_lookup` | One taxi zone ID | dbt seed with zone, borough, and service zone names. |
| `stg_taxi_trips` | One source taxi record | Standardizes taxi column names. |
| `stg_weather_hourly` | One weather hour | Expands the weather arrays into hourly records. |
| `int_taxi_trips_clean` | One retained taxi record | Keeps pickups in `[2025-01-01, 2026-06-01)` and adds the pickup hour and trip quality flags. |
| `int_taxi_hourly` | One pickup hour | Aggregates citywide trip counts and metrics. |
| `mart_taxi_weather_hourly` | One weather hour | Combines the citywide hourly taxi metrics with the weather timeline. |
| `mart_taxi_routes_hourly` | One pickup hour, pickup zone ID, dropoff zone ID, and validity flag | Counts trips, sums amounts for valid trips, and adds pickup and dropoff zone names. |

The routes mart keeps valid and invalid trips in separate rows. To calculate the number of trips for a selection, sum `trip_count`; counting rows in the mart would give a different result.

The routes mart also stores `total_valid_amount`, the sum of `total_amount` for valid trips in each group. Invalid groups have a value of zero. This supports zone-level monetary measures without treating route rows as individual trips.

Weather is one representative hourly series for New York City, not an average of observations from every taxi zone. The citywide weather mart and the routes mart remain separate so weather measurements are not multiplied by the number of routes.

Weather timestamps preserve Open-Meteo local clock values in a UTC-typed column without converting the clock time. This allows them to match the timezone-naive taxi pickup hours; `America/New_York` remains timezone metadata.

## Data quality

Suspicious taxi records remain available for analysis. A valid trip has dropoff after pickup, duration of at most 240 minutes, distance greater than zero and at most 100 miles, and non-negative fare and total amount. Missing passenger count is informational.

dbt checks cover required fields, accepted flag values, unique weather hours, hourly metric consistency, and the unique combination of pickup hour, pickup zone ID, dropoff zone ID, and validity in the routes mart.

The routes mart was checked against `int_taxi_trips_clean`: summing its `trip_count` gives the same **67,721,846** retained trips. A separate SQL test found no duplicate route keys. The column tests for the routes mart also passed.

## Verified results

| Metric | Result |
|---|---:|
| Raw taxi records | 67,721,884 |
| Retained taxi records | 67,721,846 |
| Valid trips | 62,242,363 |
| Invalid trips | 5,479,483 |
| Citywide weather mart rows | 12,384 |
| Routes mart rows | 29,451,015 |
| Trips summed from routes mart | 67,721,846 |
| Taxi zones in lookup seed | 265 |
| Taxi zone boundaries available for the map | 263 |

The retained taxi model restricts pickup time to January 2025 through May 2026. The weather timeline has two hours without taxi records: 2025-03-09 02:00 and 2026-03-08 02:00. Weather comparisons exclude these rows using `has_taxi_records = 1`; missing precipitation values are also excluded. Timestamps use local wall-clock hours, so the repeated autumn hour is not represented separately.

The routes mart is sorted by pickup hour, pickup location ID, dropoff location ID, and validity, and partitioned by pickup month.

## Taxi zone map

Taxi zone boundaries come from the [NYC TLC trip data page](https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page). The original Shapefile is stored in `data/references/taxi_zones/`.

The prepared file `data/references/taxi_zones.geojson` contains 263 zone boundaries. Its `location_id` corresponds to the IDs in `dbt/seeds/taxi_zone_lookup.csv` and the routes mart.

To recreate the GeoJSON from the Shapefile, run this command from the repository root when the output file does not already exist:

See [map preparation](docs/MAP_PREPARATION.md) for the optional DuckDB command.

Zone 264 (`Unknown`) and zone 265 (`Outside of NYC`) have no boundaries. Their trips remain in the route data and tables, but these zones cannot be colored on the map.

## Setup and execution

Prerequisites: Python 3.12 or newer, `uv`, Docker with Compose, the Sling CLI, and DuckDB for reproducing the GeoJSON. Run commands from the repository root.

### 1. Configure the environment

```bash
cp -n .env.example .env
cp -n dbt/profiles.yml.example dbt/profiles.yml
uv sync --locked
```

Set the ClickHouse database, user, and password in `.env`. Keep credentials out of Git. Export the environment variables before running dbt:

```bash
set -a
. ./.env
set +a
```

### 2. Start ClickHouse

```bash
docker compose up -d clickhouse
```

### 3. Download and load the source data

```bash
uv run python scripts/download_taxi_data.py
uv run python scripts/download_weather_data.py
```

Configure a local Sling connection named `NYC_TAXI_CLICKHOUSE` using the ClickHouse credentials. For the initial load into a fresh database:

```bash
sling run -r sling/taxi_to_clickhouse.yaml
sling run -r sling/weather_to_clickhouse.yaml
```

The Sling replication files use full refresh and replace their target tables. Do not repeat this step merely to rebuild the dbt marts.

### 4. Load the zone seed and build the marts

```bash
uv run dbt seed --project-dir dbt --profiles-dir dbt --select taxi_zone_lookup

uv run dbt build --project-dir dbt --profiles-dir dbt \
  --select +mart_taxi_weather_hourly +mart_taxi_routes_hourly
```


</details>
