-- 09_performance.sql
-- Performance tests: the three caches, partition pruning on a 69-million-row table,
-- clustering, and warehouse sizing. Timings in the comments are measured results.
--
--   Cache            Where it lives                How long                          Cost
--   Result cache     Snowflake services layer      24 hours if query and data match  Free
--   Warehouse cache  The warehouse's local disk    Until the warehouse suspends      Speeds up queries that run anyway
--   Metadata         Snowflake services layer      Always                            Free (COUNT/MIN/MAX on a table)

use role sysadmin;
use warehouse claims_wh;

-- 1. Result cache: first run 3.9 s, second run 386 ms
select group_id, count(*) as claims, sum(total_paid_amt) as paid
from claims_db.marts.paid_claims
group by all
order by paid desc;

-- 2. Turn off the result cache and clear the warehouse cache: rerun 762 ms
alter session set use_cached_result = false;

alter warehouse claims_wh suspend;

select count(*), min(service_from_date), max(service_from_date)
from claims_db.raw.claims;

show warehouses like 'CLAIMS_WH';

-- 3. Metadata answers COUNT/MIN/MAX without scanning the table (see the query above)


-- 4. Build a 69-million-row test table (each claim x 1,000), loaded in service-date order
create or replace table claims_db.raw.claims_big as
select c.* replace (
         c.claim_id || '-' || g.n                 as claim_id,
         dateadd(day, -g.n, c.service_from_date)  as service_from_date
       )
from claims_db.raw.claims c,
     (select seq4() as n from table(generator(rowcount => 1000))) g
order by service_from_date;


select count(*) from claims_db.raw.claims_big;


-- 5. Partition pruning: a date filter skips most micro-partitions; a member filter can't
select count(*), sum(total_paid_amt)
from claims_db.raw.claims_big
where service_from_date between '2026-09-01' and '2026-09-30';

select count(*), sum(total_paid_amt)
from claims_db.raw.claims_big
where member_id = 'M0000001';


-- 6. The same data sorted by member: now the member filter prunes and the date filter doesn't
create or replace table claims_db.raw.claims_big_by_member as
select * from claims_db.raw.claims_big
order by member_id;


select count(*), sum(total_paid_amt)
from claims_db.raw.claims_big_by_member
where member_id = 'M0000001';

select count(*), sum(total_paid_amt)
from claims_db.raw.claims_big_by_member
where service_from_date between '2026-09-01' and '2026-09-30';

-- 7. How well the table is clustered on service date
select system$clustering_information('claims_db.raw.claims_big', '(service_from_date)');

alter session set use_cached_result = false;

-- 8. Warehouse sizing: X-Small 4.0 s, Medium 2.3 s, then 3.1 s back on X-Small
select member_id,
       count(distinct claim_id)   as claims,
       sum(total_paid_amt)        as paid
from claims_db.raw.claims_big
group by member_id
order by paid desc
limit 20;

alter warehouse claims_wh set warehouse_size = 'medium';
alter warehouse claims_wh set warehouse_size = 'xsmall';


-- 9. Clean up
drop table claims_db.raw.claims_big;
drop table claims_db.raw.claims_big_by_member;
alter session set use_cached_result = true;
show warehouses like 'CLAIMS_WH';