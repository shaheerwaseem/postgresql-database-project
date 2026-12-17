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
-- End-to-end login mapping and door check-in authorization.
SELECT b.booking_id AS demo_bid, bl.line_no AS demo_line
FROM ticket.booking b JOIN ticket.booking_line bl USING(booking_id)
WHERE b.status='CONFIRMED'
AND NOT EXISTS (SELECT 1 FROM ticket.check_in c WHERE c.booking_id=bl.booking_id AND c.line_no=bl.line_no)
ORDER BY b.booking_id,bl.line_no LIMIT 1 \gset
SELECT set_config('ticket.demo_bid', :'demo_bid', true);
SELECT set_config('ticket.demo_line', :'demo_line', true);

SET SESSION AUTHORIZATION staff13;
CALL ticket.check_in_ticket(:demo_bid,:demo_line,'Demo Gate');
RESET SESSION AUTHORIZATION;
DO $check$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM ticket.check_in WHERE booking_id=current_setting('ticket.demo_bid')::integer AND line_no=current_setting('ticket.demo_line')::integer)
    OR (SELECT status FROM ticket.booking WHERE booking_id=current_setting('ticket.demo_bid')::integer)<>'CHECKED_IN' THEN
  RAISE EXCEPTION 'Door check-in failed';
 END IF;
 RAISE NOTICE 'PASS door staff login check-in';
END;
$check$;
SET SESSION AUTHORIZATION staff1;
SELECT count(*) FROM ticket.booking;
RESET SESSION AUTHORIZATION;
ROLLBACK;
