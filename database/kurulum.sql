-- Bu giriş dosyası psql içindir.
-- DataGrip alternatifi: 01–06 ve ardından 08 dosyasını çalıştır.
-- Daha önce kurulmuş otel_proje için 03, 06 ve 08 güncelleme dosyalarını çalıştır.
\set ON_ERROR_STOP on
\ir 01_schema.sql
\ir 02_triggers.sql
\ir 03_views.sql
\ir 04_fonksiyonlar.sql
\ir 05_prosedurler.sql
\ir 06_otel_kurallari.sql
\ir 08_kullanici_erisim.sql
