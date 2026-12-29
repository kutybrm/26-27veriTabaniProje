-- Boş PostgreSQL veritabanında bir kez çalıştırın. Örnek veri dahildir.
-- DataGrip alternatifi: 01, 02, 03, 04, 06, 08, 09 dosyasını çalıştır.
-- Daha önce kurulmuş otel_proje için 03, 06, 08 ve 09 güncelleme dosyalarını çalıştır.
BEGIN;

SET LOCAL search_path TO public;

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

COMMIT;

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

BEGIN;
SET LOCAL search_path TO public;

ALTER TABLE rezervasyon ADD COLUMN IF NOT EXISTS odemesonu timestamptz;

CREATE OR REPLACE VIEW vw_gunluk_hareketlilik AS

SELECT
    m.ad || ' ' || m.soyad AS misafir,
    m.telefonno,
    o.odanumarasi,
    'Giriş Yapacak' AS islemturu,
    r.giristarihi AS tarih
FROM rezervasyon r
JOIN misafir m ON r.misafirid = m.misafirid
JOIN oda o ON r.odaid = o.odaid
WHERE r.giristarihi = CURRENT_DATE
AND r.durum IN ('Beklemede','Onaylandi') AND r.odemesonu IS NULL
AND NOT EXISTS (SELECT 1 FROM konaklama k WHERE k.rezervasyonid=r.rezervasyonid)

UNION ALL

SELECT
    m.ad || ' ' || m.soyad AS misafir,
    m.telefonno,
    o.odanumarasi,
    'Çıkış Yapacak' AS islemturu,
    r.cikistarihi AS tarih
FROM rezervasyon r
JOIN misafir m ON r.misafirid = m.misafirid
JOIN oda o ON r.odaid = o.odaid
WHERE r.cikistarihi = CURRENT_DATE
AND r.durum IN ('Beklemede','Onaylandi') AND r.odemesonu IS NULL
AND EXISTS (SELECT 1 FROM konaklama k WHERE k.rezervasyonid=r.rezervasyonid AND k.durum='Aktif');

create or replace view vw_oda_guncel_durum(odanumarasi, tipadi, odadurumu, sontemizliktarihi) as
SELECT o.odanumarasi,
       ot.tipadi,
       o.durum                    AS odadurumu,
       (SELECT max(tk.temizliktarihi) AS max
        FROM temizlikkaydi tk
        WHERE tk.odaid = o.odaid
          AND tk.durum = 'Tamamlandi') AS sontemizliktarihi
FROM oda o
         JOIN odatipi ot ON o.tipid = ot.tipid;

COMMIT;

BEGIN;

SET LOCAL search_path TO public;

CREATE OR REPLACE FUNCTION sp_bos_odalari_getir(p_giris date, p_cikis date, p_tip_id integer)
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

CREATE OR REPLACE FUNCTION sp_aylik_rapor(p_yil integer, p_ay integer)
RETURNS TABLE (
    raporyili integer,
    raporayi integer,
    toplamrezervasyonsayisi bigint,
    ayliktoplamgelir numeric
)
LANGUAGE plpgsql
AS $$
DECLARE
    dolu bigint; toplam bigint; oran numeric; gelir numeric;
BEGIN
    -- Eski çağrı imzası korunur. Net gelirin tek kaynağı aylık prosedürdür.
    CALL public.pr_aylik_rapor(p_yil,p_ay,dolu,toplam,oran,gelir);
    RETURN QUERY SELECT p_yil,p_ay,count(*),gelir
    FROM public.rezervasyon r
    WHERE r.giristarihi >= make_date(p_yil,p_ay,1)
      AND r.giristarihi < make_date(p_yil,p_ay,1) + interval '1 month';
END;
$$;

COMMIT;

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

-- Aktif hesap, bugün çıkış yapılırsa ödenecek tutarı gösterir.
-- Giriş ve çıkış aynı gün ise en az bir gece alınır.
ALTER TABLE rezervasyon ADD COLUMN IF NOT EXISTS gecefiyatlari numeric[];

CREATE OR REPLACE FUNCTION public.sp_konaklama_tutar_hesapla(p_konaklama_id integer)
RETURNS numeric
LANGUAGE plpgsql
SET search_path TO public
AS $$
DECLARE
    v_giris date;
    v_cikis date;
    v_tip_id integer;
    v_baslangic date;
    v_fiyatlar numeric[];
    v_teklif numeric;
    v_bitis date;
    v_oda_tutari numeric;
    v_hizmet_tutari numeric;
BEGIN
    SELECT
        k.gercekgiristarihi::date,
        GREATEST(k.gercekgiristarihi::date + 1, COALESCE(k.gercekcikistarihi::date, CURRENT_DATE)),
        o.tipid, r.giristarihi, r.gecefiyatlari, r.odemeteklifi, r.cikistarihi
    INTO v_giris, v_cikis, v_tip_id, v_baslangic, v_fiyatlar, v_teklif, v_bitis
    FROM konaklama k
    JOIN rezervasyon r USING (rezervasyonid)
    JOIN oda o USING (odaid)
    WHERE k.konaklamaid = p_konaklama_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Konaklama bulunamadı. ID: %', p_konaklama_id;
    END IF;

    SELECT COALESCE(SUM(COALESCE(v_fiyatlar[v_giris + gun - v_baslangic + 1], s.gecelikfiyat, t.temelfiyat)), 0)
    INTO v_oda_tutari
    FROM odatipi t
    CROSS JOIN generate_series(0, v_cikis - v_giris - 1) AS geceler(gun)
    LEFT JOIN sezonfiyati s ON s.tipid = t.tipid
        AND v_giris + geceler.gun BETWEEN s.baslangictarihi AND s.bitistarihi
    WHERE t.tipid = v_tip_id;

    -- Eski online rezervasyonun tüm geceleri kullanıldıysa kayıtlı toplamı koru.
    IF v_fiyatlar IS NULL AND v_teklif IS NOT NULL AND v_giris=v_baslangic AND v_cikis=v_bitis THEN
        v_oda_tutari := v_teklif;
    END IF;

    SELECT COALESCE(SUM(adet * birimfiyat), 0)
    INTO v_hizmet_tutari
    FROM konaklamahizmeti
    WHERE konaklamaid = p_konaklama_id;

    RETURN v_oda_tutari + v_hizmet_tutari;
END;
$$;

CREATE OR REPLACE PROCEDURE public.sp_checkout_yap(
    IN p_konaklama_id integer, IN p_odeme_yontemi public.odemeyontemi
)
LANGUAGE plpgsql
SET search_path TO public
AS $$
DECLARE
    v_toplam numeric;
BEGIN
    -- Gerçek çıkış yazıldıktan sonra ücret hesaplanır.
    UPDATE konaklama
    SET durum = 'CikisYapildi', gercekcikistarihi = CURRENT_TIMESTAMP
    WHERE konaklamaid = p_konaklama_id AND durum = 'Aktif';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aktif konaklama bulunamadı veya zaten çıkış yapılmış.';
    END IF;

    IF EXISTS (SELECT 1 FROM odeme WHERE konaklamaid = p_konaklama_id) THEN
        RAISE EXCEPTION 'Konaklamada daha önce kaydedilmiş ödeme var.';
    END IF;

    v_toplam := sp_konaklama_tutar_hesapla(p_konaklama_id);
    INSERT INTO odeme (konaklamaid, tutar, yontem)
    VALUES (p_konaklama_id, v_toplam, p_odeme_yontemi);
EXCEPTION
    WHEN OTHERS THEN
        RAISE EXCEPTION 'Check-out tamamlanamadı. Değişiklikler geri alındı: %', SQLERRM;
END;
$$;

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
$function$
;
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
    FROM odeme AS o
    WHERE o.islemtarihi >= v_ay_baslangici
      AND o.islemtarihi < v_sonraki_ay;
END;
$procedure$
;
CREATE OR REPLACE PROCEDURE public.pr_bos_odalari_getir(IN p_giris date, IN p_cikis date, IN p_tip_id integer, INOUT p_sonuc refcursor)
 LANGUAGE plpgsql
AS $procedure$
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
$procedure$
;
CREATE OR REPLACE PROCEDURE public.pr_konaklama_tutar_hesapla(IN p_konaklama_id integer, OUT p_toplam_tutar numeric)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM konaklama WHERE konaklamaid = p_konaklama_id
    ) THEN
        RAISE EXCEPTION 'Konaklama bulunamadı. ID: %', p_konaklama_id
            USING ERRCODE = '22023';
    END IF;

    p_toplam_tutar := sp_konaklama_tutar_hesapla(p_konaklama_id);
END;
$procedure$
;

DROP TRIGGER IF EXISTS trg_rezervasyon_log ON public.rezervasyon;
CREATE TRIGGER trg_rezervasyon_log AFTER INSERT OR UPDATE OR DELETE ON public.rezervasyon
FOR EACH ROW EXECUTE FUNCTION public.fn_kayit_degisikligi_logla();

DROP TRIGGER IF EXISTS trg_odeme_log ON public.odeme;
CREATE TRIGGER trg_odeme_log AFTER INSERT OR UPDATE OR DELETE ON public.odeme
FOR EACH ROW EXECUTE FUNCTION public.fn_kayit_degisikligi_logla();

COMMIT;

ALTER TABLE public.kullanici ADD COLUMN IF NOT EXISTS aktif boolean NOT NULL DEFAULT true;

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

BEGIN;
SET LOCAL search_path TO public;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM public.oda)
       OR EXISTS (SELECT 1 FROM public.misafir)
       OR EXISTS (SELECT 1 FROM public.rezervasyon) THEN
        RAISE EXCEPTION 'Örnek veri betiği boş oda, misafir ve rezervasyon tabloları gerektirir.';
    END IF;
END;
$$;

INSERT INTO odatipi (tipadi, kapasite, temelfiyat, odaaciklama)
VALUES ('Standart', 2, 1500, 'Standart oda'), ('Deluxe', 3, 2200, 'Deluxe oda'),
       ('Suit', 4, 3200, 'Suit oda');

INSERT INTO oda (odanumarasi, tipid, kat)
SELECT CASE WHEN n <= 10 THEN 100 + n ELSE 190 + n END,
       t.tipid, CASE WHEN n <= 10 THEN 1 ELSE 2 END
FROM generate_series(1, 20) AS seri(n)
JOIN odatipi t ON t.tipadi = CASE WHEN n <= 10 THEN 'Standart' WHEN n <= 17 THEN 'Deluxe' ELSE 'Suit' END;

INSERT INTO misafir (ad, soyad, eposta, pasaportno, telefonno, dogumtarihi)
SELECT 'Misafir ' || n, 'Örnek', 'misafir-' || n || '@example.invalid',
       'OTEL-TEST-' || LPAD(n::text, 3, '0'), '000' || LPAD(n::text, 7, '0'),
       DATE '1990-01-01' + (n * 90)
FROM generate_series(1, 50) AS seri(n);

WITH plan AS (
    SELECT CASE WHEN oda_sira <= 10 THEN 100 + oda_sira ELSE 190 + oda_sira END AS odanumarasi,
           DATE '2027-01-01' + tur * 3 AS giris,
           'OTEL-TEST-' || LPAD((((tur * 20 + oda_sira - 1) % 50) + 1)::text, 3, '0') AS pasaportno
    FROM generate_series(1, 20) AS odalar(oda_sira)
    CROSS JOIN generate_series(0, 9) AS turlar(tur)
)
INSERT INTO rezervasyon (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum)
SELECT m.misafirid, o.odaid, p.giris, p.giris + 2, 2, 'Tamamlandi'
FROM plan p JOIN misafir m USING (pasaportno) JOIN oda o USING (odanumarasi);

-- Bu personel kaydı örnek işlemler içindir, giriş hesabı olarak kullanılamaz.
WITH hesap AS (
    INSERT INTO kullanici (eposta, sifrehash, rol)
    VALUES ('otel-seed-resepsiyon@example.invalid', '!', 'Resepsiyon')
    RETURNING kullaniciid
)
INSERT INTO personel (kullaniciid, ad, soyad, gorev, isegiristarihi)
SELECT kullaniciid, 'Örnek', 'Resepsiyon', 'Resepsiyon', DATE '2026-12-01' FROM hesap;

INSERT INTO konaklama (rezervasyonid, gercekgiristarihi, gercekcikistarihi, personelid, durum)
SELECT r.rezervasyonid, r.giristarihi + TIME '14:00', r.cikistarihi + TIME '11:00',
       p.personelid, 'CikisYapildi'
FROM rezervasyon r
CROSS JOIN (
    SELECT p.personelid FROM personel p JOIN kullanici u USING (kullaniciid)
    WHERE u.eposta = 'otel-seed-resepsiyon@example.invalid'
) p;

INSERT INTO odeme (konaklamaid, tutar, yontem, islemtarihi)
SELECT konaklamaid, public.sp_konaklama_tutar_hesapla(konaklamaid), 'Nakit', gercekcikistarihi
FROM konaklama;

UPDATE oda SET durum = 'Bos';

INSERT INTO hizmet (ad, birimfiyat)
VALUES ('Kahvaltı', 200), ('Otopark', 100);

COMMIT;
