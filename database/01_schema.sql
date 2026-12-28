BEGIN;

SET LOCAL search_path TO public;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;

CREATE TYPE kullanicirol AS ENUM ('Misafir', 'Resepsiyon', 'Yonetici', 'Personel', 'Temizlik', 'Muhasebe');
CREATE TYPE rezervasyondurumu AS ENUM ('Beklemede', 'Onaylandi', 'IptalEdildi', 'Tamamlandi', 'NoShow');
CREATE TYPE odadurumu AS ENUM ('Bos', 'Dolu', 'Temizlikte', 'Bakimda');
CREATE TYPE konaklamadurumu AS ENUM ('Aktif', 'CikisYapildi');
CREATE TYPE odemeyontemi AS ENUM ('Nakit', 'KrediKarti', 'Havale');
CREATE TYPE temizlikdurumu AS ENUM ('Bekliyor', 'DevamEdiyor', 'Tamamlandi');

CREATE TABLE kullanici (
    kullaniciid serial PRIMARY KEY,
    eposta varchar(255) NOT NULL UNIQUE,
    sifrehash varchar(255) NOT NULL,
    rol kullanicirol NOT NULL
);

CREATE INDEX idx_kullanici_eposta ON kullanici (eposta);

CREATE TABLE odatipi (
    tipid serial PRIMARY KEY,
    tipadi varchar(100) NOT NULL,
    kapasite integer NOT NULL
        CONSTRAINT odatipi_kapasite_check CHECK (kapasite > 0),
    temelfiyat numeric(10, 2) NOT NULL
        CONSTRAINT odatipi_temelfiyat_check CHECK (temelfiyat >= 0::numeric),
    odaaciklama text
);

CREATE TABLE oda (
    odaid serial PRIMARY KEY,
    odanumarasi integer NOT NULL UNIQUE,
    tipid integer NOT NULL REFERENCES odatipi,
    kat integer NOT NULL,
    durum odadurumu DEFAULT 'Bos'::odadurumu NOT NULL
);

CREATE INDEX idx_oda_numarasi ON oda (odanumarasi);

CREATE TABLE sezonfiyati (
    sezonfiyatiid serial PRIMARY KEY,
    tipid integer NOT NULL REFERENCES odatipi,
    baslangictarihi date NOT NULL,
    bitistarihi date NOT NULL,
    gecelikfiyat numeric(10, 2) NOT NULL
        CONSTRAINT sezonfiyati_gecelikfiyat_check CHECK (gecelikfiyat >= 0::numeric),
    CONSTRAINT sezonfiyati_check CHECK (bitistarihi > baslangictarihi)
);

CREATE TABLE misafir (
    misafirid serial PRIMARY KEY,
    kullaniciid integer UNIQUE REFERENCES kullanici,
    ad varchar(100) NOT NULL,
    soyad varchar(100) NOT NULL,
    tcno varchar(11) UNIQUE,
    pasaportno varchar(50) UNIQUE,
    telefonno varchar(20) NOT NULL,
    dogumtarihi date
);

CREATE TABLE personel (
    personelid serial PRIMARY KEY,
    kullaniciid integer NOT NULL UNIQUE REFERENCES kullanici,
    ad varchar(100) NOT NULL,
    soyad varchar(100) NOT NULL,
    gorev varchar(100) NOT NULL,
    isegiristarihi date NOT NULL
);

CREATE TABLE rezervasyon (
    rezervasyonid serial PRIMARY KEY,
    misafirid integer NOT NULL REFERENCES misafir,
    odaid integer NOT NULL REFERENCES oda,
    giristarihi date NOT NULL,
    cikistarihi date NOT NULL,
    kisisayisi integer NOT NULL
        CONSTRAINT rezervasyon_kisisayisi_check CHECK (kisisayisi > 0),
    durum rezervasyondurumu DEFAULT 'Beklemede'::rezervasyondurumu NOT NULL,
    olusturmatarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT rezervasyon_oda_tarih_cakisma
        EXCLUDE USING gist (odaid WITH =, daterange(giristarihi, cikistarihi, '[)'::text) WITH &&),
    CONSTRAINT rezervasyon_check CHECK (cikistarihi > giristarihi)
);

CREATE INDEX idx_rezervasyon_tarihleri ON rezervasyon (giristarihi, cikistarihi);

CREATE TABLE rezervasyonmisafir (
    rezervasyonmisafirid serial PRIMARY KEY,
    rezervasyonid integer NOT NULL REFERENCES rezervasyon ON DELETE CASCADE,
    misafirid integer NOT NULL REFERENCES misafir,
    UNIQUE (rezervasyonid, misafirid)
);

CREATE TABLE temizlikkaydi (
    temizlikkaydiid serial PRIMARY KEY,
    odaid integer NOT NULL REFERENCES oda,
    personelid integer NOT NULL REFERENCES personel,
    temizliktarihi date NOT NULL,
    durum temizlikdurumu DEFAULT 'Bekliyor'::temizlikdurumu NOT NULL
);

CREATE TABLE konaklama (
    konaklamaid serial PRIMARY KEY,
    rezervasyonid integer NOT NULL UNIQUE REFERENCES rezervasyon,
    gercekgiristarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL,
    gercekcikistarihi timestamp,
    personelid integer NOT NULL REFERENCES personel,
    durum konaklamadurumu DEFAULT 'Aktif'::konaklamadurumu NOT NULL
);

CREATE TABLE konaklamaodagecmisi (
    gecmisid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    odaid integer NOT NULL REFERENCES oda,
    baslangictarihi timestamp NOT NULL,
    bitistarihi timestamp
);

CREATE TABLE hizmet (
    hizmetid serial PRIMARY KEY,
    ad varchar(100) NOT NULL,
    birimfiyat numeric(10, 2) NOT NULL
        CONSTRAINT hizmet_birimfiyat_check CHECK (birimfiyat >= 0::numeric),
    aciklama text
);

CREATE TABLE konaklamahizmeti (
    konaklamahizmetiid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    hizmetid integer NOT NULL REFERENCES hizmet,
    adet integer DEFAULT 1 NOT NULL
        CONSTRAINT konaklamahizmeti_adet_check CHECK (adet > 0),
    birimfiyat numeric(10, 2) NOT NULL
        CONSTRAINT konaklamahizmeti_birimfiyat_check CHECK (birimfiyat >= 0::numeric),
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE TABLE odeme (
    odemeid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    tutar numeric(10, 2) NOT NULL
        CONSTRAINT odeme_tutar_check CHECK (tutar > 0::numeric),
    yontem odemeyontemi NOT NULL,
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE TABLE islemlog (
    logid serial PRIMARY KEY,
    kullaniciid integer REFERENCES kullanici,
    tabloadi varchar(100) NOT NULL,
    islemturu varchar(100) NOT NULL,
    aciklama text NOT NULL,
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE VIEW vw_gunluk_hareketlilik(misafir, telefonno, odanumarasi, islemturu, tarih) AS
SELECT (m.ad::text || ' '::text) || m.soyad::text AS misafir,
       m.telefonno,
       o.odanumarasi,
       'Giriş Yapacak'::text AS islemturu,
       r.giristarihi AS tarih
FROM rezervasyon r
JOIN misafir m ON r.misafirid = m.misafirid
JOIN oda o ON r.odaid = o.odaid
WHERE r.giristarihi = CURRENT_DATE
  AND r.durum <> ALL (ARRAY ['IptalEdildi'::rezervasyondurumu, 'NoShow'::rezervasyondurumu])
UNION ALL
SELECT (m.ad::text || ' '::text) || m.soyad::text AS misafir,
       m.telefonno,
       o.odanumarasi,
       'Çıkış Yapacak'::text AS islemturu,
       r.cikistarihi AS tarih
FROM rezervasyon r
JOIN misafir m ON r.misafirid = m.misafirid
JOIN oda o ON r.odaid = o.odaid
WHERE r.cikistarihi = CURRENT_DATE
  AND r.durum <> ALL (ARRAY ['IptalEdildi'::rezervasyondurumu, 'NoShow'::rezervasyondurumu]);

CREATE VIEW vw_oda_guncel_durum(odanumarasi, tipadi, odadurumu, sontemizliktarihi) AS
SELECT o.odanumarasi,
       ot.tipadi,
       o.durum AS odadurumu,
       (SELECT max(tk.temizliktarihi) AS max
        FROM temizlikkaydi tk
        WHERE tk.odaid = o.odaid) AS sontemizliktarihi
FROM oda o
JOIN odatipi ot ON o.tipid = ot.tipid;

CREATE FUNCTION fn_rezervasyon_cakisma_kontrol() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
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

CREATE TRIGGER trg_rezervasyon_cakisma
    BEFORE INSERT OR UPDATE ON rezervasyon
    FOR EACH ROW
    EXECUTE PROCEDURE fn_rezervasyon_cakisma_kontrol();

CREATE FUNCTION fn_rezervasyon_logla() RETURNS trigger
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

CREATE FUNCTION fn_oda_durum_guncelle() RETURNS trigger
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

CREATE TRIGGER trg_oda_durum_otomasyonu
    AFTER INSERT OR UPDATE ON konaklama
    FOR EACH ROW
    EXECUTE PROCEDURE fn_oda_durum_guncelle();

CREATE FUNCTION fn_odeme_logla() RETURNS trigger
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

CREATE FUNCTION sp_bos_odalari_getir(p_giris date, p_cikis date, p_tip_id integer)
RETURNS TABLE (odanumarasi integer, kat integer, tipadi character varying)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT o.odanumarasi, o.kat, ot.tipadi::varchar
    FROM oda o
    JOIN odatipi ot ON o.tipid = ot.tipid
    WHERE o.tipid = p_tip_id
      AND o.odaid NOT IN (
          SELECT r.odaid
          FROM rezervasyon r
          WHERE r.durum IN ('Beklemede', 'Onaylandi')
            AND r.giristarihi < p_cikis
            AND r.cikistarihi > p_giris
      );
END;
$$;

CREATE FUNCTION sp_konaklama_tutar_hesapla(p_konaklama_id integer) RETURNS numeric
LANGUAGE plpgsql
AS $$
DECLARE
    v_toplam_oda_tutari numeric(10, 2) := 0;
    v_hizmet_tutari numeric(10, 2) := 0;
    v_oda_tip_id integer;
    v_giris date;
    v_cikis date;
    v_gun date;
    v_gunluk_fiyat numeric(10, 2);
BEGIN
    SELECT r.giristarihi, r.cikistarihi, o.tipid
    INTO v_giris, v_cikis, v_oda_tip_id
    FROM konaklama k
    JOIN rezervasyon r ON k.rezervasyonid = r.rezervasyonid
    JOIN oda o ON r.odaid = o.odaid
    WHERE k.konaklamaid = p_konaklama_id;

    v_gun := v_giris;
    WHILE v_gun < v_cikis LOOP
        SELECT coalesce(
            (SELECT gecelikfiyat
             FROM sezonfiyati
             WHERE tipid = v_oda_tip_id
               AND v_gun >= baslangictarihi AND v_gun <= bitistarihi
             LIMIT 1),
            (SELECT temelfiyat FROM odatipi WHERE tipid = v_oda_tip_id)
        ) INTO v_gunluk_fiyat;

        v_toplam_oda_tutari := v_toplam_oda_tutari + v_gunluk_fiyat;
        v_gun := v_gun + 1;
    END LOOP;

    SELECT coalesce(sum(adet * birimfiyat), 0)
    INTO v_hizmet_tutari
    FROM konaklamahizmeti
    WHERE konaklamaid = p_konaklama_id;

    RETURN v_toplam_oda_tutari + v_hizmet_tutari;
END;
$$;

CREATE FUNCTION sp_aylik_rapor(p_yil integer, p_ay integer)
RETURNS TABLE (
    raporyili integer,
    raporayi integer,
    toplamrezervasyonsayisi bigint,
    ayliktoplamgelir numeric
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT p_yil AS raporyili,
           p_ay AS raporayi,
           (SELECT count(*)
            FROM rezervasyon
            WHERE extract(year FROM giristarihi) = p_yil
              AND extract(month FROM giristarihi) = p_ay) AS toplamrezervasyonsayisi,
           coalesce((SELECT sum(tutar)
                     FROM odeme
                     WHERE extract(year FROM islemtarihi) = p_yil
                       AND extract(month FROM islemtarihi) = p_ay), 0.00) AS ayliktoplamgelir;
END;
$$;

CREATE PROCEDURE sp_checkout_yap(
    IN p_konaklama_id integer,
    IN p_odeme_yontemi odemeyontemi
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_toplam_tutar numeric(10, 2);
BEGIN
    SELECT sp_konaklama_tutar_hesapla(p_konaklama_id) INTO v_toplam_tutar;

    UPDATE konaklama
    SET durum = 'CikisYapildi',
        gercekcikistarihi = current_timestamp
    WHERE konaklamaid = p_konaklama_id AND durum = 'Aktif';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aktif bir konaklama bulunamadı veya zaten çıkış yapılmış!';
    END IF;

    INSERT INTO odeme (konaklamaid, tutar, yontem)
    VALUES (p_konaklama_id, v_toplam_tutar, p_odeme_yontemi);
EXCEPTION
    WHEN OTHERS THEN
        RAISE EXCEPTION 'Check out işlemi sırasında hata oluştu bundan ötürü sistem eski haline döndürüldü. Hata: %', SQLERRM;
END;
$$;

CREATE PROCEDURE pr_bos_odalari_getir(
    IN p_giris date,
    IN p_cikis date,
    IN p_tip_id integer,
    INOUT p_sonuc refcursor
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_giris IS NULL OR p_cikis IS NULL OR p_cikis <= p_giris THEN
        RAISE EXCEPTION 'Çıkış tarihi giriş tarihinden sonra olmalıdır.'
            USING ERRCODE = '22023';
    END IF;

    IF p_tip_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM odatipi WHERE tipid = p_tip_id
    ) THEN
        RAISE EXCEPTION 'Geçerli bir oda tipi seçilmelidir.'
            USING ERRCODE = '22023';
    END IF;

    OPEN p_sonuc FOR
        SELECT uygun.odanumarasi, uygun.kat, uygun.tipadi
        FROM sp_bos_odalari_getir(p_giris, p_cikis, p_tip_id) AS uygun
        JOIN oda AS o ON o.odanumarasi = uygun.odanumarasi
        WHERE o.durum <> 'Bakimda'
        ORDER BY uygun.odanumarasi;
END;
$$;

CREATE PROCEDURE pr_konaklama_tutar_hesapla(
    IN p_konaklama_id integer,
    OUT p_toplam_tutar numeric
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM konaklama WHERE konaklamaid = p_konaklama_id
    ) THEN
        RAISE EXCEPTION 'Konaklama bulunamadı. ID: %', p_konaklama_id
            USING ERRCODE = '22023';
    END IF;

    p_toplam_tutar := sp_konaklama_tutar_hesapla(p_konaklama_id);
END;
$$;

CREATE PROCEDURE pr_aylik_rapor(
    IN p_yil integer,
    IN p_ay integer,
    OUT p_dolu_oda_gecesi bigint,
    OUT p_toplam_oda_gecesi bigint,
    OUT p_doluluk_yuzdesi numeric,
    OUT p_aylik_gelir numeric
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ay_baslangici date;
    v_sonraki_ay date;
BEGIN
    IF p_yil IS NULL OR p_yil NOT BETWEEN 1 AND 9999
        OR p_ay IS NULL OR p_ay NOT BETWEEN 1 AND 12 THEN
        RAISE EXCEPTION 'Geçerli bir yıl ve 1–12 arasında bir ay girilmelidir.'
            USING ERRCODE = '22023';
    END IF;

    v_ay_baslangici := make_date(p_yil, p_ay, 1);
    v_sonraki_ay := (v_ay_baslangici + INTERVAL '1 month')::date;

    -- Kapasite, toplam oda sayısının ayın gün sayısıyla çarpımıdır.
    SELECT count(*) * (v_sonraki_ay - v_ay_baslangici)
    INTO p_toplam_oda_gecesi
    FROM oda;

    -- Her oda ve gece ikilisini bir kez say.
    SELECT count(DISTINCT (
        coalesce(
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
        greatest(k.gercekgiristarihi::date, v_ay_baslangici)::timestamp,
        (
            least(
                coalesce(k.gercekcikistarihi::date, CURRENT_DATE + 1),
                v_sonraki_ay
            ) - 1
        )::timestamp,
        INTERVAL '1 day'
    ) AS takvim(gece);

    p_doluluk_yuzdesi := coalesce(
        round(100.0 * p_dolu_oda_gecesi / nullif(p_toplam_oda_gecesi, 0), 2),
        0.00
    );

    SELECT coalesce(sum(o.tutar), 0.00)
    INTO p_aylik_gelir
    FROM odeme AS o
    WHERE o.islemtarihi >= v_ay_baslangici
      AND o.islemtarihi < v_sonraki_ay;
END;
$$;

CREATE FUNCTION fn_kayit_degisikligi_logla() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_aciklama text;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_aciklama := 'Yeni: ' || to_jsonb(NEW)::text;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW IS NOT DISTINCT FROM OLD THEN
            RETURN NEW;
        END IF;

        v_aciklama := 'Eski: ' || to_jsonb(OLD)::text
                   || ' | Yeni: ' || to_jsonb(NEW)::text;
    ELSE
        v_aciklama := 'Silinen: ' || to_jsonb(OLD)::text;
    END IF;

    INSERT INTO public.islemlog (tabloadi, islemturu, aciklama)
    VALUES (TG_TABLE_NAME, TG_OP, v_aciklama);

    -- AFTER tetikleyicisinde dönüş değeri kullanılmaz.
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_rezervasyon_log
    AFTER INSERT OR UPDATE OR DELETE ON rezervasyon
    FOR EACH ROW
    EXECUTE PROCEDURE fn_kayit_degisikligi_logla();

CREATE TRIGGER trg_odeme_log
    AFTER INSERT OR UPDATE OR DELETE ON odeme
    FOR EACH ROW
    EXECUTE PROCEDURE fn_kayit_degisikligi_logla();

COMMIT;