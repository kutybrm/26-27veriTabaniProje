-- Çalışan otel veritabanında da tekrar uygulanabilir.
BEGIN;
SET LOCAL search_path TO public;

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;

ALTER TABLE public.misafir ADD COLUMN IF NOT EXISTS eposta varchar(255);
UPDATE public.misafir m SET eposta = k.eposta
FROM public.kullanici k
WHERE m.kullaniciid = k.kullaniciid AND m.eposta IS NULL;
-- Önceki örnek veri kurulumundaki kayıtlar için sentetik iletişim adresleri.
UPDATE public.misafir
SET eposta = 'misafir-' || (substring(pasaportno FROM 11)::integer) || '@example.invalid'
WHERE eposta IS NULL AND pasaportno ~ '^OTEL-TEST-(00[1-9]|0[1-4][0-9]|050)$'
  AND soyad = 'Örnek';

CREATE INDEX IF NOT EXISTS idx_misafir_eposta ON public.misafir (eposta);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conrelid = 'public.rezervasyon'::regclass
                     AND conname = 'rezervasyon_oda_tarih_cakisma') THEN
        ALTER TABLE public.rezervasyon ADD CONSTRAINT rezervasyon_oda_tarih_cakisma
            EXCLUDE USING gist (odaid WITH =, daterange(giristarihi, cikistarihi, '[)') WITH &&)
            WHERE (durum IN ('Beklemede', 'Onaylandi'));
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conrelid = 'public.sezonfiyati'::regclass
                     AND conname = 'sezonfiyati_tip_tarih_cakisma') THEN
        -- Sezonun başlangıç ve bitiş günleri fiyata dahildir.
        ALTER TABLE public.sezonfiyati ADD CONSTRAINT sezonfiyati_tip_tarih_cakisma
            EXCLUDE USING gist (tipid WITH =, daterange(baslangictarihi, bitistarihi, '[]') WITH &&);
    END IF;
END;
$$;

COMMIT;
