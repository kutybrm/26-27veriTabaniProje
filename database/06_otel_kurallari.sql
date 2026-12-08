-- Çalışan otel veritabanında da tekrar uygulanabilir.
BEGIN;
SET LOCAL search_path TO public;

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

COMMIT;
