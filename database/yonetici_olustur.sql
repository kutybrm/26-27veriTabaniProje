-- İlk yönetici için OTEL_YONETICI_EPOSTA ve OTEL_YONETICI_PAROLA
-- ortam değişkenlerini ayarlayıp bu dosyayı psql ile çalıştır.
\set ON_ERROR_STOP on
\getenv eposta OTEL_YONETICI_EPOSTA
\getenv parola OTEL_YONETICI_PAROLA
\if :{?eposta}
\else
    \echo 'OTEL_YONETICI_EPOSTA tanımlanmalıdır.'
    \quit
\endif
\if :{?parola}
\else
    \echo 'OTEL_YONETICI_PAROLA tanımlanmalıdır.'
    \quit
\endif
SELECT length(trim(:'eposta')) BETWEEN 1 AND 255
       AND trim(:'eposta') ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
       AND length(:'parola') >= 8
       AND octet_length(:'parola') <= 72 AS gecerli \gset
\if :gecerli
BEGIN;
SET LOCAL search_path TO public;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
INSERT INTO public.kullanici (eposta, sifrehash, rol)
VALUES (lower(trim(:'eposta')), crypt(:'parola', gen_salt('bf', 12)), 'Yonetici');
COMMIT;
\else
    \echo 'Geçerli e-posta ve en az 8 karakter, en fazla 72 bayt parola girilmeli.'
\endif
