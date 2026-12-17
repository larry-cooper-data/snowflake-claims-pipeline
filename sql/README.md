# SQL files

Snowflake SQL for the pipeline. Run the files in numbered order; 00–05 and 11 build the
pipeline, and the rest show individual Snowflake features on the same data.

| File | What it does |
|---|---|
| 00_setup.sql | Warehouse, database, schemas, file format, stage |
| 01_create_raw_tables.sql | The 14 RAW tables |
| 02_load.sql | One `COPY INTO` per table (the manual version) |
| 03_load_raw_proc.sql | The `load_raw` procedure that loads every table in a loop |
| 04_staging.sql | Staging views: deduplicate, standardize, flag |
| 05_marts.sql | The paid claims mart |
| 06_time_travel.sql | Recovery: Time Travel, cloning, `SWAP WITH` and `UNDROP` |
| 07_streams_tasks.sql | Incremental processing with a stream and a scheduled task |
| 08_merge.sql | Change-only `MERGE` and the Type 2 member dimension |
| 09_performance.sql | Caching, partition pruning, clustering and warehouse sizing |
| 10_data_quality_checks.sql | Six post-load checks with expected results |
| 11_task_graph.sql | Nightly task graph: load, data quality gate, publish |
| 12_security.sql | Role-based access, future grants and column masking |
| 13_json.sql | Semi-structured data: build, unload, load and flatten JSON |
| 14_sharing.sql | Secure views and Secure Data Sharing, one partner per employer group |
