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
ROLLBACK;
