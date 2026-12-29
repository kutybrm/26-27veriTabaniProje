CREATE OR REPLACE FUNCTION fn_rezervasyon_cakisma_kontrol() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.durum NOT IN ('Beklemede','Onaylandi') THEN
        RETURN NEW;
    END IF;

    PERFORM 1 FROM oda o JOIN odatipi t USING (tipid)
    WHERE o.odaid = NEW.odaid AND t.kapasite >= NEW.kisisayisi
    FOR SHARE OF o, t;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Oda bulunamadı veya kişi sayısı kapasiteyi aşıyor.'
            USING ERRCODE = '23514';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM Rezervasyon
        WHERE OdaID = NEW.OdaID
          AND RezervasyonID IS DISTINCT FROM NEW.RezervasyonID
          AND Durum IN ('Beklemede', 'Onaylandi')
          AND NEW.GirisTarihi < CikisTarihi
          AND NEW.CikisTarihi > GirisTarihi
    ) THEN
        RAISE EXCEPTION 'İşlem Reddedildi: Bu oda belirtilen tarihlerde dolu!';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_rezervasyon_cakisma
    BEFORE INSERT OR UPDATE ON rezervasyon
    FOR EACH ROW
    EXECUTE FUNCTION fn_rezervasyon_cakisma_kontrol();

CREATE OR REPLACE FUNCTION fn_oda_durum_guncelle() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_oda_id int;
BEGIN
    SELECT OdaID INTO v_oda_id
    FROM Rezervasyon
    WHERE RezervasyonID = NEW.RezervasyonID;

    IF TG_OP = 'INSERT' OR (TG_OP = 'UPDATE' AND NEW.Durum = 'Aktif') THEN
        UPDATE Oda SET Durum = 'Dolu' WHERE OdaID = v_oda_id;
    ELSIF TG_OP = 'UPDATE' AND NEW.Durum = 'CikisYapildi' AND OLD.Durum != 'CikisYapildi' THEN
        UPDATE Oda SET Durum = 'Temizlikte' WHERE OdaID = v_oda_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_oda_durum_otomasyonu
    AFTER INSERT OR UPDATE ON konaklama
    FOR EACH ROW
    EXECUTE FUNCTION fn_oda_durum_guncelle();

-- Rezervasyon, ödeme ve demo ödeme aynı günlük fonksiyonunu kullanır.
CREATE OR REPLACE FUNCTION public.fn_kayit_degisikligi_logla()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_aciklama TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_aciklama := 'Yeni: ' || to_jsonb(NEW)::TEXT;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW IS NOT DISTINCT FROM OLD THEN
            RETURN NEW;
        END IF;

        v_aciklama := 'Eski: ' || to_jsonb(OLD)::TEXT
                   || ' | Yeni: ' || to_jsonb(NEW)::TEXT;
    ELSE
        v_aciklama := 'Silinen: ' || to_jsonb(OLD)::TEXT;
    END IF;

    INSERT INTO public.islemlog (tabloadi, islemturu, aciklama)
    VALUES (TG_TABLE_NAME, TG_OP, v_aciklama);

    RETURN NULL;
END;
$function$;

CREATE OR REPLACE TRIGGER trg_rezervasyon_log AFTER INSERT OR UPDATE OR DELETE ON public.rezervasyon
FOR EACH ROW EXECUTE FUNCTION public.fn_kayit_degisikligi_logla();

CREATE OR REPLACE TRIGGER trg_odeme_log AFTER INSERT OR UPDATE OR DELETE ON public.odeme
FOR EACH ROW EXECUTE FUNCTION public.fn_kayit_degisikligi_logla();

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

-- Aynı oda ve tarihler korunduğunda durum değişiklikleri fiyatı yenilemez.
CREATE OR REPLACE FUNCTION public.fn_geceleri_kaydet() RETURNS trigger
LANGUAGE plpgsql SET search_path TO public AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF (OLD.odaid, OLD.giristarihi, OLD.cikistarihi) =
           (NEW.odaid, NEW.giristarihi, NEW.cikistarihi) THEN
            RETURN NEW;
        END IF;
        IF OLD.odemesonu IS NOT NULL OR EXISTS (
            SELECT 1 FROM demo_odeme WHERE rezervasyonid=NEW.rezervasyonid
        ) THEN
            RAISE EXCEPTION 'Ödeme bağlantılı rezervasyonun oda veya tarihi değiştirilemez.'
                USING ERRCODE = '23514';
        END IF;
        DELETE FROM rezervasyongecesi WHERE rezervasyonid=NEW.rezervasyonid;
    END IF;
    PERFORM fn_fiyat_sabitle(NEW.rezervasyonid, false);
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_gece_fiyati
AFTER INSERT OR UPDATE OF odaid, giristarihi, cikistarihi ON public.rezervasyon
FOR EACH ROW EXECUTE FUNCTION public.fn_geceleri_kaydet();

CREATE OR REPLACE FUNCTION public.fn_kapasite_koru() RETURNS trigger
LANGUAGE plpgsql SET search_path TO public AS $$
DECLARE
    sinir integer;
BEGIN
    IF TG_TABLE_NAME = 'odatipi' THEN
        IF NEW.kapasite >= OLD.kapasite THEN RETURN NEW; END IF;
        IF EXISTS (SELECT 1 FROM oda o JOIN rezervasyon r USING(odaid)
                   WHERE o.tipid=NEW.tipid AND r.durum IN ('Beklemede','Onaylandi')
                     AND r.kisisayisi > NEW.kapasite) THEN
            RAISE EXCEPTION 'Aktif rezervasyon için kapasite yetersiz.' USING ERRCODE='23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'oda' THEN
        SELECT kapasite INTO sinir FROM odatipi WHERE tipid=NEW.tipid FOR SHARE;
        IF EXISTS (SELECT 1 FROM rezervasyon WHERE odaid=NEW.odaid
                   AND durum IN ('Beklemede','Onaylandi') AND kisisayisi>sinir) THEN
            RAISE EXCEPTION 'Yeni oda tipi rezervasyona uygun değil.' USING ERRCODE='23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_tip_kapasite BEFORE UPDATE OF kapasite ON public.odatipi
FOR EACH ROW EXECUTE FUNCTION public.fn_kapasite_koru();

CREATE OR REPLACE TRIGGER trg_oda_tip_kapasite BEFORE UPDATE OF tipid ON public.oda
FOR EACH ROW EXECUTE FUNCTION public.fn_kapasite_koru();
