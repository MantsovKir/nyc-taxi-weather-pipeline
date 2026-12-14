# Taxi zone map preparation

The repository includes `data/references/taxi_zones.geojson`; this step is optional. To recreate it from the included Shapefile, run from the repository root when the output does not already exist. DuckDB's spatial extension must be available.

```bash
duckdb -c "LOAD spatial;
SET geometry_always_xy = true;
COPY (
    SELECT
        LocationID AS location_id,
        zone,
        borough,
        ST_Transform(geom, 'EPSG:2263', 'EPSG:4326', true) AS geom
    FROM ST_Read('data/references/taxi_zones/taxi_zones.shp')
) TO 'data/references/taxi_zones.geojson'
WITH (FORMAT GDAL, DRIVER 'GeoJSON', SRS 'EPSG:4326');"
```

The file contains 263 boundaries. Zone 264 (`Unknown`) and zone 265 (`Outside of NYC`) have no map geometry.
