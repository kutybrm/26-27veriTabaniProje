BEGIN;

SET LOCAL search_path TO public;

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
    -- Online teklifte erken çıkış için gecelik fiyatları sırayla sakla.
    IF TG_OP = 'INSERT' AND NEW.odemeteklifi IS NOT NULL THEN
        SELECT array_agg(coalesce(s.gecelikfiyat,t.temelfiyat) ORDER BY n)
        INTO NEW.gecefiyatlari
        FROM oda o JOIN odatipi t USING(tipid)
        CROSS JOIN generate_series(0,NEW.cikistarihi-NEW.giristarihi-1) n
        LEFT JOIN sezonfiyati s ON s.tipid=t.tipid
            AND NEW.giristarihi+n BETWEEN s.baslangictarihi AND s.bitistarihi
        WHERE o.odaid=NEW.odaid;
        IF (SELECT sum(f) FROM unnest(NEW.gecefiyatlari) f) <> NEW.odemeteklifi THEN
            RAISE EXCEPTION 'Fiyat değişti. Lütfen özeti yeniden açın.';
        END IF;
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
    EXECUTE PROCEDURE fn_rezervasyon_cakisma_kontrol();

CREATE OR REPLACE FUNCTION fn_rezervasyon_logla() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_kullanici_id int;
BEGIN
    SELECT KullaniciID INTO v_kullanici_id
    FROM Misafir
    WHERE MisafirID = NEW.MisafirID;

    IF OLD.Durum IS DISTINCT FROM NEW.Durum THEN
        INSERT INTO IslemLog (KullaniciID, TabloAdi, IslemTuru, Aciklama)
        VALUES (
            v_kullanici_id,
            'Rezervasyon',
            'UPDATE',
            'Durum değiştirildi: ' || OLD.Durum || ' -> ' || NEW.Durum
        );
    END IF;

    RETURN NEW;
END;
$$;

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
    EXECUTE PROCEDURE fn_oda_durum_guncelle();

CREATE OR REPLACE FUNCTION fn_odeme_logla() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO IslemLog (TabloAdi, IslemTuru, Aciklama)
        VALUES (
            'Odeme',
            'INSERT',
            'Yeni ödeme alındı. Tutar: ' || NEW.Tutar || ' TL, Yöntem: ' || NEW.Yontem
        );
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO IslemLog (TabloAdi, IslemTuru, Aciklama)
        VALUES (
            'Odeme',
            'UPDATE',
            'Ödeme güncellendi. Eski Tutar: ' || OLD.Tutar || ' -> Yeni Tutar: ' || NEW.Tutar
        );
    END IF;

    RETURN NEW;
END;
$$;

COMMIT;
