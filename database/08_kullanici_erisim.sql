-- Mevcut otel şemasına da güvenle tekrar uygulanabilir.
ALTER TABLE public.kullanici ADD COLUMN IF NOT EXISTS aktif boolean NOT NULL DEFAULT true;
