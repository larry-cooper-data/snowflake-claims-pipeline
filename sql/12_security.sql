-- 12_security.sql
-- Role-based access and column masking.
-- * Privileges go to roles, never directly to users. The custom ANALYST role is granted to
--   SYSADMIN so it sits in the role tree.
-- * Reading one view takes four grants: warehouse, database, schema and SELECT. Future
--   grants cover views created later.
-- * Views run as their owner, so ANALYST can read the MARTS views while RAW stays locked.
-- * Masking policies hide member last names and show birth dates as the year only, for every
--   role except SYSADMIN. They apply at query time; the stored data is not changed.

-- 1. Create the ANALYST role
use role useradmin;

create role if not exists analyst;

grant role analyst to role sysadmin;

set me = current_user();
grant role analyst to user identifier($me);

show grants of role analyst;

-- 2. Grant read access to the MARTS views only
use role sysadmin;

grant usage on warehouse claims_wh to role analyst;
grant usage on database claims_db to role analyst;
grant usage on schema claims_db.marts to role analyst;
grant select on all views in schema claims_db.marts to role analyst;
grant select on future views in schema claims_db.marts to role analyst;

show grants of role analyst;

-- 3. Test as ANALYST: the mart works, RAW is refused
use role analyst;

select count(*), sum(total_paid_amt)
from claims_db.marts.paid_claims;

select count(*) from claims_db.raw.claims;   -- expected: insufficient privileges

-- Secondary roles stay active by default, so test with them turned off
use role analyst;
use secondary roles none;

use secondary roles all;
use role sysadmin;

-- 4. Column masking policies
use role sysadmin;

create or replace masking policy claims_db.raw.mask_name as (val varchar)
  returns varchar ->
  case when current_role() in ('SYSADMIN', 'ACCOUNTADMIN') then val
       else '*** MASKED ***'
  end;

create or replace masking policy claims_db.raw.mask_birth_date as (val date)
  returns date ->
  case when current_role() in ('SYSADMIN', 'ACCOUNTADMIN') then val
       else date_trunc('year', val)
  end;

alter table claims_db.raw.members modify column last_name
  set masking policy claims_db.raw.mask_name;

alter table claims_db.raw.members modify column birth_date
  set masking policy claims_db.raw.mask_birth_date;


select member_id, last_name, birth_date from claims_db.raw.members limit 3;


-- 5. Test masking as ANALYST through a staging view
use role sysadmin;
grant usage on schema claims_db.staging to role analyst;
grant select on view claims_db.staging.stg_members to role analyst;


use role analyst;
select member_id, first_name, last_name, birth_date
from claims_db.staging.stg_members
limit 5;

use role sysadmin;
