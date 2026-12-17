-- 06_time_travel.sql
-- Recovery with Time Travel and zero-copy cloning: undo a bad UPDATE on a test copy of
-- MEMBERS, swap the restored table into place, bring back a dropped table with UNDROP,
-- and clone the whole database as a throwaway dev copy.

use role sysadmin;
use warehouse claims_wh;

-- 1. Work on a clone so the real MEMBERS table is never touched
create or replace table claims_db.raw.members_restore_test
  clone claims_db.raw.members;

select count(*) from claims_db.raw.members_restore_test;

-- 2. The mistake: an UPDATE with no WHERE clause
update claims_db.raw.members_restore_test
set last_name = 'OOPS';

set bad_update = last_query_id();

select * from claims_db.raw.members_restore_test limit 10;   -- every last name is now OOPS

-- 3. Time Travel: read the table as it was just before that statement
select last_name, count(*)
from claims_db.raw.members_restore_test
  before(statement => $bad_update)
group by all
order by 2 desc
limit 10;

-- 4. Clone the table as of that moment
create or replace table claims_db.raw.members_restored
  clone claims_db.raw.members_restore_test
  before(statement => $bad_update);

-- 5. Swap the restored copy into place (a metadata-only rename, so it is instant)
alter table claims_db.raw.members_restore_test
  swap with claims_db.raw.members_restored;

select count(*)                     as members,
       count_if(last_name = 'OOPS') as oops_rows          -- expected: 0
from claims_db.raw.members_restore_test;

-- 6. UNDROP restores a dropped table within the Time Travel retention period.
--    After the swap, MEMBERS_RESTORED holds the damaged rows.
drop table claims_db.raw.members_restored;
undrop table claims_db.raw.members_restored;

select count(*), count_if(last_name = 'OOPS')            -- expected: every row
from claims_db.raw.members_restored;

drop table claims_db.raw.members_restored;

-- 7. Clone the whole database for a dev copy. No data is copied until it changes.
create database claims_dev clone claims_db;

show schemas in database claims_dev;

-- Changes to the clone never touch CLAIMS_DB
select count(*) from claims_dev.raw.claims;
truncate table claims_dev.raw.claims;
select count(*) from claims_dev.raw.claims;              -- expected: 0

select count(*) from claims_dev.staging.stg_claims;

-- Rebuild the staging view inside the clone so it reads the clone's RAW tables
select get_ddl('view', 'claims_dev.staging.stg_claims');

create or replace view claims_dev.staging.stg_claims as
select c.*,
       c.claim_status in ('P', 'A')          as is_paid_claim,
       c.service_from_date > c.received_date as is_bad_service_date
from raw.claims c
qualify row_number() over (partition by c.claim_id order by c.claim_id) = 1;

select count(*) from claims_dev.staging.stg_claims;      -- expected: 0

-- The production mart is unchanged
select count(*), sum(total_paid_amt)
from claims_db.marts.paid_claims;

-- 8. Clean up
drop database claims_dev;
drop table claims_db.raw.members_restore_test;
