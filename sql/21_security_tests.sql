BEGIN;
SET ROLE box_office_clerk;
SELECT count(*) FROM ticket.v_organizer_directory;
DO $test$
BEGIN
 BEGIN
  PERFORM commission_rate FROM ticket.organizer;
  RAISE EXCEPTION 'Confidential column exposed';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS confidential column denied'; END;
 BEGIN
  UPDATE ticket.seat_status SET status='AVAILABLE';
  RAISE EXCEPTION 'Direct seat update permitted';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS direct seat update denied'; END;
END;
$test$;
RESET ROLE;
SET ROLE finance_officer;
SELECT count(commission_rate) FROM ticket.organizer;
RESET ROLE;
SET ROLE door_staff;
SELECT count(*) FROM ticket.check_in;
RESET ROLE;
SET ROLE event_planner;
SELECT count(*) FROM ticket.performance;
RESET ROLE;
SET ROLE marketing_officer;
SELECT count(*) FROM ticket.v_monthly_sales;
RESET ROLE;
SET ROLE auditor;
SELECT count(*) FROM ticket.seat_status_history;
DO $test$
BEGIN
 BEGIN
  DELETE FROM ticket.booking WHERE false;
  RAISE EXCEPTION 'Auditor write unexpectedly permitted';
 EXCEPTION WHEN insufficient_privilege THEN RAISE NOTICE 'PASS auditor write denied'; END;
END;
$test$;
RESET ROLE;
SET ROLE ticket_admin;
SELECT count(commission_rate) FROM ticket.organizer;
RESET ROLE;
DO $test$
DECLARE n text;
BEGIN
 FOREACH n IN ARRAY ARRAY['box_office_clerk','door_staff','event_planner','marketing_officer','auditor'] LOOP
 IF has_column_privilege(n,'ticket.organizer','commission_rate','SELECT')
 OR has_column_privilege(n,'ticket.organizer','contract_fee','SELECT') THEN
 RAISE EXCEPTION 'Confidential access granted to %',n;
 END IF;
 RAISE NOTICE 'PASS confidential columns restricted for %',n;
 END LOOP;
END;
$test$;
ROLLBACK;
