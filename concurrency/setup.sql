DROP SCHEMA IF EXISTS concurrency_demo CASCADE;
CREATE SCHEMA concurrency_demo;
CREATE TABLE concurrency_demo.seats(id int PRIMARY KEY, remaining int NOT NULL);
INSERT INTO concurrency_demo.seats VALUES (1,10),(2,10);
CREATE TABLE concurrency_demo.redemption(id int PRIMARY KEY);
