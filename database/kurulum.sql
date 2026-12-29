-- Bu giriş dosyası psql içindir.
-- DataGrip alternatifi: 01, 02, 03, 04, 06, 08, 09 dosyasını çalıştır.
-- Daha önce kurulmuş otel_proje için 03, 06, 08 ve 09 güncelleme dosyalarını çalıştır.
\set ON_ERROR_STOP on
\ir 01_schema.sql
\ir 02_triggers.sql
\ir 03_views.sql
\ir 04_fonksiyonlar.sql
\ir 06_otel_kurallari.sql
\ir 08_kullanici_erisim.sql
\ir 09_demo_odeme.sql
