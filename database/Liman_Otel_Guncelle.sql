-- Mevcut otel şeması için psql güncellemesi. Örnek veri yüklemez.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL search_path TO public;
SET LOCAL lock_timeout = '10s';

\ir 06_otel_kurallari.sql
\ir 08_kullanici_erisim.sql
\ir 09_demo_odeme.sql
\ir 02_triggers.sql
\ir 03_views.sql
\ir 04_fonksiyonlar.sql
\ir 05_prosedurler.sql

COMMIT;
