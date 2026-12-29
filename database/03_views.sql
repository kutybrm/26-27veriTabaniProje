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
