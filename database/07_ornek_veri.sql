-- Yalnızca boş kurulumda isteğe bağlı örnek veri.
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

-- Örnek konaklamaların temizlik sonrası durumu.
UPDATE oda SET durum = 'Bos';

INSERT INTO hizmet (ad, birimfiyat)
VALUES ('Kahvaltı', 200), ('Otopark', 100);

COMMIT;
