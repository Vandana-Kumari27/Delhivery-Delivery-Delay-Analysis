USE delhivery_db; 
CREATE TABLE delhivery_trips (
    data VARCHAR(20),
    trip_creation_time TEXT,
    route_schedule_uuid VARCHAR(100),
    route_type VARCHAR(20),
    trip_uuid VARCHAR(100),
    source_center VARCHAR(20),
    source_name VARCHAR(100),
    destination_center VARCHAR(20),
    destination_name VARCHAR(100),
    od_start_time TEXT,
    od_end_time TEXT,
    start_scan_to_end_scan DOUBLE,
    is_cutoff VARCHAR(10),
    cutoff_factor DOUBLE,
    cutoff_timestamp TEXT,
    actual_distance_to_destination DOUBLE,
    actual_time DOUBLE,
    osrm_time DOUBLE,
    osrm_distance DOUBLE,
    factor DOUBLE,
    segment_actual_time DOUBLE,
    segment_osrm_time DOUBLE,
    segment_osrm_distance DOUBLE,
    segment_factor DOUBLE,
    Delay DOUBLE,
    IsDelayed VARCHAR(20)
);
-- LOAD DATA -------------
-- SETUP: Created delhivery_trips (26 columns) and loaded the cleaned CSV with
-- LOAD DATA INFILE. Result: 144,867 rows loaded, 0 skipped, 0 warnings.
SHOW VARIABLES LIKE 'secure_file_priv';
LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/delhivery_working_data.csv'
INTO TABLE delhivery_trips
FIELDS TERMINATED BY ','
ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;
-- Check: 144,867 rows loaded, 0 skipped, 0 warnings
SELECT COUNT(*) FROM delhivery_trips;
SELECT * FROM delhivery_trips LIMIT 10; -- quick visual check of the data

-- 3. FIX DATE COLUMNS -----
-- Dates arrived as text like '20-09-2018 02:35'. Text cannot be subtracted or
-- sorted by date, so convert it to DATETIME.
SELECT trip_creation_time, od_start_time FROM delhivery_trips LIMIT 5;

ALTER TABLE delhivery_trips
ADD COLUMN trip_creation_time_dt DATETIME,
ADD COLUMN od_start_time_dt DATETIME,
ADD COLUMN od_end_time_dt DATETIME,
ADD COLUMN cutoff_timestamp_dt DATETIME;

SET SQL_SAFE_UPDATES = 0;  -- Workbench safe mode blocks a full-table UPDATE
UPDATE delhivery_trips
SET trip_creation_time_dt = STR_TO_DATE(trip_creation_time, '%d-%m-%Y %H:%i'),
    od_start_time_dt = STR_TO_DATE(od_start_time, '%d-%m-%Y %H:%i'),
    od_end_time_dt = STR_TO_DATE(od_end_time, '%d-%m-%Y %H:%i'),
    cutoff_timestamp_dt = STR_TO_DATE(cutoff_timestamp, '%d-%m-%Y %H:%i');
-- Check: old text and new DATETIME values side by side
SELECT trip_creation_time, trip_creation_time_dt, od_start_time, od_start_time_dt 
FROM delhivery_trips LIMIT 5;

-- OBJECTIVE 1: DISTANCE VS DELAY --
-- CASE buckets distance (<=50 Short, <=200 Medium, else Long); AVG compares the groups.
select
CASE
when actual_distance_to_destination <= 50 then "Short"
when actual_distance_to_destination between 50 and 200 then "Medium"
else "long"
end as distance_category,
AVG (Delay) as avg_delay
from delhivery_trips
group by distance_category;

-- Row-level version (no GROUP BY), exported to Excel for the ANOVA test.
Select delay,
case
when actual_distance_to_destination <= 50 then "Short"
when actual_distance_to_destination between 50 and 200 then "Medium"
else "long"
end as distance__category
from delhivery_trips;

-- OBJECTIVE 2: ROUTE TYPE VS DELAY ---
-- Row-level export for the Welch t-test in Excel.
select delay, route_type from delhivery_trips; 

-- OBJECTIVE 3: PRE-TRIP DELAY VS DELAY ------------------------
-- TIMESTAMPDIFF gives minutes from trip creation to departure.
-- Exported with Delay for CORREL in Excel. Result: r = 0.008 (no relationship).
SELECT 
    TIMESTAMPDIFF(MINUTE, trip_creation_time_dt, od_start_time_dt) AS pre_trip_delay,
    Delay
FROM delhivery_trips;

-- OBJECTIVE 4: DELAY BY SOURCE HUB ---
-- Average segment delay per hub. HAVING keeps hubs with at least 50 records,
-- because averages from 1 or 2 records are noise.
-- Top result: Malvan_BllvMarg_D at about 246.3 min.
SELECT 
    source_name,
    AVG(segment_actual_time - segment_osrm_time) AS avg_segment_delay,
    COUNT(*) AS trip_count
FROM delhivery_trips
GROUP BY source_name
HAVING COUNT(*) >= 50
ORDER BY avg_segment_delay DESC;
-- Network-wide baseline for comparison. Result: about 17.7 min.
SELECT AVG(segment_actual_time - segment_osrm_time) AS overall_avg_segment_delay
FROM delhivery_trips;
-- RECONCILIATION WITH POWER BI ----
-- Malvan check: (12,793 - 479) / 50 records = 246.3 min, matching Power BI
-- after fixing the segment_delay column there.
select sum(segment_actual_time) from delhivery_trips where source_name= 'Malvan_BllvMarg_D (Maharashtra)';
select sum(segment_osrm_time) from delhivery_trips where source_name= 'Malvan_BllvMarg_D (Maharashtra)';
