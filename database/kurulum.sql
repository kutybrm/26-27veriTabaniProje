-- Bu giriş dosyası psql içindir.
-- Boş hedef veritabanına: psql -h localhost -U postgres -d otel_proje -f database/kurulum.sql
-- Örnek veriyi ayrıca (boş şemada): psql -h localhost -U postgres -d otel_proje -f database/07_ornek_veri.sql
-- DataGrip alternatifi: 01–06 ve ardından 08 dosyasını çalıştır.
-- Daha önce kurulmuş otel_proje için 03, 06 ve 08 güncelleme dosyalarını çalıştır.
-- İlk giriş hesabı için yonetici_olustur.sql içindeki komutu kullan.
-- Uygulama bağlantısı: OTEL_DB_URL, OTEL_DB_USER, OTEL_DB_PASSWORD.
\set ON_ERROR_STOP on
\ir 01_schema.sql
\ir 02_triggers.sql
\ir 03_views.sql
\ir 04_fonksiyonlar.sql
\ir 05_prosedurler.sql
\ir 06_otel_kurallari.sql
\ir 08_kullanici_erisim.sql
