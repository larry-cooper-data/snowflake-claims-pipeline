-- 07_streams_tasks.sql
-- Incremental processing: a stream records the rows inserted, updated or deleted in
-- CLAIMS since they were last read, and a scheduled task loads only those new rows into
-- a log table. The task skips any run where the stream has no data.
-- Oracle equivalents: a stream is like a materialized view log (it holds changes, not
-- data); a task is like a DBMS_SCHEDULER job.

-- 1. One-time setup: SYSADMIN needs permission to run tasks
use role accountadmin;
grant execute task on account to role sysadmin;
use role sysadmin;
use database claims_db;

-- 2. Start tracking changes on CLAIMS
create or replace stream claims_db.raw.claims_stream
  on table claims_db.raw.claims;

select count(*) from claims_db.raw.claims_stream;   -- expected: 0

-- 3. Add 5 test claims and read them from the stream
insert into raw.claims
select * replace(
'NEW' || claim_id as claim_id
)
from raw.claims
limit 5;

select claim_id, claim_status, total_paid_amt, metadata$action, metadata$isupdate
from raw.claims_stream;


-- 4. Consume the stream into a log table (reading it in DML empties the stream)
create table if not exists claims_db.raw.claims_arrival_log (
  claim_id       varchar,
  claim_status   varchar,
  total_paid_amt number(12,2),
  logged_at      timestamp_ltz default current_timestamp()
);

insert into claims_db.raw.claims_arrival_log (claim_id, claim_status, total_paid_amt)
select claim_id, claim_status, total_paid_amt
from raw.claims_stream
where metadata$action = 'INSERT';

select count(*) from claims_db.raw.claims_stream;
select * from claims_db.raw.claims_arrival_log;


-- 5. Automate it: a task that runs every minute, but only when the stream has data
create or replace task claims_db.raw.log_new_claims
  warehouse = claims_wh
  schedule = '1 minute'
  when system$stream_has_data('claims_db.raw.claims_stream')
as
  insert into claims_db.raw.claims_arrival_log (claim_id, claim_status, total_paid_amt)
  select claim_id, claim_status, total_paid_amt
  from claims_db.raw.claims_stream
  where metadata$action = 'INSERT';


-- Tasks are created suspended; resume to start the schedule
alter task claims_db.raw.log_new_claims resume;


-- 6. Test the task: remove the first test rows, add 3 more, and check the log
delete from claims_db.raw.claims where claim_id like 'NEW%';

select count(*) from claims_db.raw.claims;


show tasks in schema claims_db.raw;


insert into claims_db.raw.claims
select * replace ('NEW2' || claim_id as claim_id)
from claims_db.raw.claims
where claim_id not like 'NEW%'
limit 3;

select *
from claims_db.raw.claims_arrival_log
order by logged_at;


select *
from table(claims_db.information_schema.task_history(task_name => 'LOG_NEW_CLAIMS'))
order by scheduled_time desc
limit 5;

-- 7. Clean up
alter task claims_db.raw.log_new_claims suspend;
drop task claims_db.raw.log_new_claims;
drop stream claims_db.raw.claims_stream;
drop table claims_db.raw.claims_arrival_log;


delete from claims_db.raw.claims where claim_id like 'NEW%';

select count(*) from claims_db.raw.claims;
