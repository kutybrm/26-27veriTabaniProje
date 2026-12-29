-- Yalnızca örnek verili ayrı demo veritabanında, dosyanın tamamını çalıştırın.
-- Kayıtlar geri alınır. Otomatik kimlik sayaçları ilerleyebilir.
BEGIN;
SET LOCAL search_path TO public;
CREATE TEMP TABLE sunum_sonuc (
    asama text, konaklama text, cikis_zamani timestamp, oda text, odeme_sayisi bigint
) ON COMMIT DROP;
DO $$
DECLARE
    o_id integer;
    r_id integer;
    k_id integer;
    alan text;
BEGIN
    INSERT INTO oda (odanumarasi, tipid, kat)
    SELECT 9902, min(tipid), 1 FROM odatipi WHERE temelfiyat > 0 RETURNING odaid INTO o_id;
    INSERT INTO rezervasyon (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum)
    SELECT min(misafirid), o_id, CURRENT_DATE, CURRENT_DATE+1, 1, 'Onaylandi'
    FROM misafir RETURNING rezervasyonid INTO r_id;
    INSERT INTO konaklama (rezervasyonid, personelid)
    SELECT r_id, min(personelid) FROM personel RETURNING konaklamaid INTO k_id;
    IF sp_konaklama_tutar_hesapla(k_id) <= 0 THEN
        RAISE EXCEPTION 'Pozitif fiyatlı oda gerekiyor.';
    END IF;
    INSERT INTO sunum_sonuc
    SELECT '1. Çıkış öncesi', k.durum, k.gercekcikistarihi, o.durum,
           (SELECT count(*) FROM odeme WHERE konaklamaid=k_id)
    FROM konaklama k CROSS JOIN oda o WHERE k.konaklamaid=k_id AND o.odaid=o_id;
    BEGIN
        -- Pozitif borç var, ödeme yöntemi bilerek boş gönderiliyor.
        CALL sp_checkout_yap(k_id, NULL::odemeyontemi);
        RAISE EXCEPTION 'Beklenen ödeme hatası oluşmadı.';
    EXCEPTION WHEN not_null_violation THEN
        GET STACKED DIAGNOSTICS alan = COLUMN_NAME;
        IF alan IS DISTINCT FROM 'yontem' THEN RAISE; END IF;
        RAISE NOTICE 'Beklenen hata %: % boş olamaz. Çıkış geri alındı.', SQLSTATE, alan;
    END;
    INSERT INTO sunum_sonuc
    SELECT '2. Hata sonrası (23502)', k.durum, k.gercekcikistarihi, o.durum,
           (SELECT count(*) FROM odeme WHERE konaklamaid=k_id)
    FROM konaklama k CROSS JOIN oda o WHERE k.konaklamaid=k_id AND o.odaid=o_id;
    IF (SELECT count(*) FROM sunum_sonuc WHERE konaklama='Aktif' AND cikis_zamani IS NULL
        AND oda='Dolu' AND odeme_sayisi=0) <> 2 THEN
        RAISE EXCEPTION 'Geri alma doğrulanamadı.';
    END IF;
END;
$$;
SELECT * FROM sunum_sonuc ORDER BY asama;
-- Yukarıdaki iç blok çıkışı zaten geri aldı. Bu komut test verilerini temizler.
ROLLBACK;
