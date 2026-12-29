BEGIN;
CREATE TEMP TABLE tarih_test AS
SELECT r.rezervasyonid, r.odaid, r.giristarihi + g AS giristarihi, r.cikistarihi + g AS cikistarihi
FROM public.rezervasyon r CROSS JOIN generate_series(0,999) AS g;
ANALYZE tarih_test;
EXPLAIN ANALYZE SELECT * FROM tarih_test WHERE giristarihi = DATE '2027-07-01';
CREATE INDEX tarih_test_idx ON tarih_test(giristarihi,cikistarihi);
EXPLAIN ANALYZE SELECT * FROM tarih_test WHERE giristarihi = DATE '2027-07-01';
ROLLBACK;
BEGIN;
CREATE TEMP TABLE oda_test AS SELECT g AS odanumarasi, 1 AS kat FROM generate_series(1,200000) g;
CREATE TEMP TABLE misafir_test AS SELECT g AS id, ('misafir-'||g||'@example.invalid')::varchar(255) AS eposta FROM generate_series(1,200000) g;
ANALYZE oda_test;
ANALYZE misafir_test;
EXPLAIN ANALYZE SELECT * FROM oda_test WHERE odanumarasi=101;
CREATE INDEX oda_test_idx ON oda_test(odanumarasi);
EXPLAIN ANALYZE SELECT * FROM oda_test WHERE odanumarasi=101;
EXPLAIN ANALYZE SELECT * FROM misafir_test WHERE eposta='misafir-101@example.invalid';
CREATE INDEX misafir_test_idx ON misafir_test(eposta);
EXPLAIN ANALYZE SELECT * FROM misafir_test WHERE eposta='misafir-101@example.invalid';
ROLLBACK;
