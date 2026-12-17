BEGIN;
DO $roles$
DECLARE n text;
BEGIN
 FOREACH n IN ARRAY ARRAY['ticket_admin','box_office_clerk','door_staff','event_planner','finance_officer','marketing_officer','auditor'] LOOP
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname=n) THEN EXECUTE format('CREATE ROLE %I NOLOGIN',n); END IF;
 END LOOP;
END;
$roles$;
-- Demonstration login principals match seeded staff e-mail local parts.
-- No passwords are stored in the repo; DB administrator configures authentication.
DO $logins$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='staff1') THEN
  CREATE ROLE staff1 LOGIN;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='staff13') THEN
  CREATE ROLE staff13 LOGIN;
 END IF;
END;
$logins$;
GRANT box_office_clerk TO staff1;
GRANT door_staff TO staff13;
REVOKE ALL ON SCHEMA ticket FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA ticket FROM PUBLIC;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA ticket FROM PUBLIC;
GRANT USAGE ON SCHEMA ticket TO ticket_admin,box_office_clerk,door_staff,event_planner,finance_officer,marketing_officer,auditor;
GRANT ALL ON ALL TABLES IN SCHEMA ticket TO ticket_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA ticket TO ticket_admin;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA ticket TO ticket_admin;
GRANT SELECT ON ticket.v_organizer_directory,ticket.v_seat_availability TO box_office_clerk,door_staff,event_planner,marketing_officer,auditor;
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.customer,ticket.performance TO box_office_clerk;
GRANT INSERT(customer_id,performance_id,clerk_id,sales_channel) ON ticket.booking TO box_office_clerk;
GRANT USAGE ON SEQUENCE ticket.booking_booking_id_seq TO box_office_clerk;
GRANT EXECUTE ON PROCEDURE ticket.hold_seats(integer,integer[]),ticket.confirm_booking(integer),ticket.move_booking(integer,integer,integer[]) TO box_office_clerk;
GRANT EXECUTE ON PROCEDURE ticket.check_in_ticket(integer,integer,text) TO door_staff;
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.check_in TO door_staff;
GRANT SELECT ON ticket.event,ticket.performance,ticket.venue,ticket.hall,ticket.price_list TO event_planner;
GRANT SELECT ON ticket.organizer,ticket.booking,ticket.payment,ticket.refund,ticket.v_booking_balance,ticket.audit_log TO finance_officer;
GRANT SELECT ON ticket.v_monthly_sales,ticket.event TO marketing_officer;
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.payment,ticket.refund,ticket.event,ticket.performance,ticket.seat_status,ticket.seat_status_history TO auditor;
COMMIT;
