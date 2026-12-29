BEGIN;
SET LOCAL search_path TO public;

-- Eski tam kapsamlı kısıt, iptalden sonra aynı odayı yeniden ayırmayı engeller.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_constraint c JOIN pg_index i ON i.indexrelid = c.conindid
               WHERE c.conrelid = 'public.rezervasyon'::regclass
                 AND c.conname = 'rezervasyon_oda_tarih_cakisma' AND i.indpred IS NULL) THEN
        ALTER TABLE rezervasyon DROP CONSTRAINT rezervasyon_oda_tarih_cakisma;
        ALTER TABLE rezervasyon ADD CONSTRAINT rezervasyon_oda_tarih_cakisma
            EXCLUDE USING gist (odaid WITH =, daterange(giristarihi, cikistarihi, '[)') WITH &&)
            WHERE (durum IN ('Beklemede', 'Onaylandi'));
    END IF;
END;
$$;

ALTER TABLE rezervasyon ADD COLUMN IF NOT EXISTS odemeteklifi numeric(12,2);
CREATE INDEX IF NOT EXISTS bekleyen_odeme ON rezervasyon(odemesonu) WHERE odemesonu IS NOT NULL;

CREATE TABLE IF NOT EXISTS demo_odeme (
    rezervasyonid integer PRIMARY KEY REFERENCES rezervasyon,
    tutar numeric(12,2) NOT NULL CHECK (tutar > 0),
    tarih timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    iade numeric(12,2) NOT NULL DEFAULT 0 CHECK (iade BETWEEN 0 AND tutar),
    iadetarihi timestamp,
    CHECK ((iade = 0) = (iadetarihi IS NULL))
);
CREATE OR REPLACE TRIGGER trg_demo_odeme_log AFTER INSERT OR UPDATE OR DELETE ON demo_odeme
FOR EACH ROW EXECUTE FUNCTION fn_kayit_degisikligi_logla();

-- Doğrudan konaklama ekleyen eski uç da bekleyen ödemeyi atlayamaz.
CREATE OR REPLACE FUNCTION public.fn_demo_giris_kontrol() RETURNS trigger
LANGUAGE plpgsql SET search_path TO public AS $$
DECLARE
    v_rez rezervasyon%ROWTYPE;
BEGIN
    SELECT * INTO v_rez FROM rezervasyon WHERE rezervasyonid = NEW.rezervasyonid FOR UPDATE;
    IF v_rez.odemesonu IS NOT NULL OR v_rez.durum IN ('IptalEdildi', 'NoShow') THEN
        RAISE EXCEPTION 'Rezervasyon girişe uygun değil.';
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_demo_giris BEFORE INSERT ON konaklama
FOR EACH ROW EXECUTE FUNCTION fn_demo_giris_kontrol();

-- İade, ilk tahsilatın ayını değiştirmeden kendi tarihinde düşülür.
CREATE OR REPLACE VIEW odeme_hareketi AS
SELECT p.odemeid, k.rezervasyonid, p.tutar, p.yontem::text AS yontem, p.islemtarihi
FROM odeme p JOIN konaklama k USING (konaklamaid)
UNION ALL
SELECT rezervasyonid, rezervasyonid, tutar, 'Online', tarih FROM demo_odeme
UNION ALL
SELECT rezervasyonid, rezervasyonid, -iade, 'Iade', iadetarihi FROM demo_odeme WHERE iade > 0;

CREATE OR REPLACE FUNCTION public.fn_demo_iptal() RETURNS trigger
LANGUAGE plpgsql SET search_path TO public AS $$
BEGIN
    IF NEW.durum IN ('IptalEdildi','NoShow') THEN
        NEW.odemesonu := NULL;
        UPDATE demo_odeme SET iade = tutar, iadetarihi = CURRENT_TIMESTAMP
        WHERE rezervasyonid = NEW.rezervasyonid AND iade = 0;
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_demo_iptal BEFORE UPDATE OF durum ON rezervasyon
FOR EACH ROW EXECUTE FUNCTION fn_demo_iptal();

CREATE OR REPLACE PROCEDURE public.sp_checkout_yap(
    IN p_konaklama_id integer, IN p_odeme_yontemi public.odemeyontemi
)
LANGUAGE plpgsql SET search_path TO public AS $$
DECLARE
    v_rez integer;
    v_kalan numeric;
BEGIN
    UPDATE konaklama SET durum = 'CikisYapildi', gercekcikistarihi = CURRENT_TIMESTAMP
    WHERE konaklamaid = p_konaklama_id AND durum = 'Aktif'
    RETURNING rezervasyonid INTO v_rez;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aktif konaklama bulunamadı veya zaten çıkış yapılmış.';
    END IF;
    IF EXISTS (SELECT 1 FROM odeme WHERE konaklamaid = p_konaklama_id) THEN
        RAISE EXCEPTION 'Konaklamada daha önce kaydedilmiş ödeme var.';
    END IF;
    v_kalan := sp_konaklama_tutar_hesapla(p_konaklama_id)
        - COALESCE((SELECT tutar - iade FROM demo_odeme WHERE rezervasyonid = v_rez), 0);
    IF v_kalan > 0 THEN
        INSERT INTO odeme (konaklamaid, tutar, yontem)
        VALUES (p_konaklama_id, v_kalan, p_odeme_yontemi);
    ELSIF v_kalan < 0 THEN
        UPDATE demo_odeme SET iade = -v_kalan, iadetarihi = CURRENT_TIMESTAMP
        WHERE rezervasyonid = v_rez;
    END IF;
    UPDATE rezervasyon SET durum = 'Tamamlandi' WHERE rezervasyonid = v_rez;
END;
$$;

CREATE OR REPLACE PROCEDURE public.pr_aylik_rapor(IN p_yil integer, IN p_ay integer, OUT p_dolu_oda_gecesi bigint, OUT p_toplam_oda_gecesi bigint, OUT p_doluluk_yuzdesi numeric, OUT p_aylik_gelir numeric)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_ay_baslangici DATE;
    v_sonraki_ay DATE;
BEGIN
    IF p_yil IS NULL OR p_yil NOT BETWEEN 1 AND 9999
        OR p_ay IS NULL OR p_ay NOT BETWEEN 1 AND 12 THEN
        RAISE EXCEPTION 'Geçerli bir yıl ve 1–12 arasında bir ay girilmelidir.'
            USING ERRCODE = '22023';
    END IF;

    v_ay_baslangici := make_date(p_yil, p_ay, 1);
    v_sonraki_ay := (v_ay_baslangici + INTERVAL '1 month')::DATE;

    SELECT COUNT(*) * (v_sonraki_ay - v_ay_baslangici)
    INTO p_toplam_oda_gecesi
    FROM oda;

    SELECT COUNT(DISTINCT (
        COALESCE(
            (
                SELECT g.odaid
                FROM konaklamaodagecmisi AS g
                WHERE g.konaklamaid = k.konaklamaid
                  AND g.baslangictarihi < takvim.gece + INTERVAL '1 day'
                  AND (
                      g.bitistarihi IS NULL
                      OR g.bitistarihi >= takvim.gece + INTERVAL '1 day'
                  )
                ORDER BY g.baslangictarihi DESC, g.gecmisid DESC
                LIMIT 1
            ),
            r.odaid
        ),
        takvim.gece
    ))
    INTO p_dolu_oda_gecesi
    FROM konaklama AS k
    JOIN rezervasyon AS r ON r.rezervasyonid = k.rezervasyonid
    -- Yalnızca seçilen aya denk gelen geceleri üret. Çıkış günü hariçtir.
    CROSS JOIN LATERAL generate_series(
        GREATEST(k.gercekgiristarihi::DATE, v_ay_baslangici)::TIMESTAMP,
        (
            LEAST(
                COALESCE(k.gercekcikistarihi::DATE, CURRENT_DATE + 1),
                v_sonraki_ay
            ) - 1
        )::TIMESTAMP,
        INTERVAL '1 day'
    ) AS takvim(gece);

    p_doluluk_yuzdesi := COALESCE(
        ROUND(100.0 * p_dolu_oda_gecesi / NULLIF(p_toplam_oda_gecesi, 0), 2),
        0.00
    );

    SELECT COALESCE(SUM(o.tutar), 0.00)
    INTO p_aylik_gelir
    FROM public.odeme_hareketi AS o
    WHERE o.islemtarihi >= v_ay_baslangici
      AND o.islemtarihi < v_sonraki_ay;
END;
$procedure$
;
COMMIT;
