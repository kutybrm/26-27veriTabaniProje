-- 07 örnek verisi yüklenmiş ayrı bir test veritabanında çalıştırın.
-- Kayıtlar geri alınır, otomatik kimlik dizileri ilerler.
BEGIN;
SET LOCAL search_path TO public;
DO $$
DECLARE
    oda_id integer;
    rez_id integer;
    kon_id integer;
    fiyat numeric;
    fark integer;
    net numeric;
BEGIN
    INSERT INTO oda (odanumarasi, tipid, kat)
    SELECT 9901, min(tipid), 1 FROM odatipi RETURNING odaid INTO oda_id;

    FOREACH fark IN ARRAY ARRAY[0, 200, -200] LOOP
        INSERT INTO rezervasyon (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum)
        SELECT min(misafirid), oda_id, CURRENT_DATE, CURRENT_DATE + 1, 1, 'Onaylandi' FROM misafir
        RETURNING rezervasyonid INTO rez_id;

        INSERT INTO konaklama (rezervasyonid, personelid)
        SELECT rez_id, min(personelid) FROM personel RETURNING konaklamaid INTO kon_id;
        fiyat := sp_konaklama_tutar_hesapla(kon_id);
        INSERT INTO demo_odeme (rezervasyonid, tutar) VALUES (rez_id, fiyat - LEAST(fark, 0));
        IF fark > 0 THEN
            INSERT INTO konaklamahizmeti (konaklamaid, hizmetid, adet, birimfiyat)
            SELECT kon_id, min(hizmetid), 1, fark FROM hizmet;
        END IF;
        CALL sp_checkout_yap(kon_id, 'Nakit');
        SELECT sum(tutar) INTO net FROM odeme_hareketi WHERE rezervasyonid = rez_id;
        IF net IS DISTINCT FROM fiyat + GREATEST(fark, 0)
           OR (SELECT count(*) FROM odeme WHERE konaklamaid = kon_id) <> (fark > 0)::integer
           OR (SELECT iade FROM demo_odeme WHERE rezervasyonid = rez_id) <> GREATEST(-fark, 0) THEN
            RAISE EXCEPTION 'Bakiye hatası, beklenen fark %', fark;
        END IF;
        IF (SELECT durum FROM rezervasyon WHERE rezervasyonid = rez_id) IS DISTINCT FROM 'Tamamlandi' THEN
            RAISE EXCEPTION 'Çıkış sonrası rezervasyon kapanmadı.';
        END IF;
        UPDATE oda SET durum = 'Bos' WHERE odaid = oda_id;
    END LOOP;

    INSERT INTO rezervasyon (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum)
    SELECT min(misafirid), oda_id, CURRENT_DATE, CURRENT_DATE + 1, 1, 'Onaylandi' FROM misafir
    RETURNING rezervasyonid INTO rez_id;
    INSERT INTO demo_odeme (rezervasyonid, tutar) VALUES (rez_id, fiyat);
    UPDATE rezervasyon SET durum = 'IptalEdildi' WHERE rezervasyonid = rez_id;
    IF (SELECT sum(tutar) FROM odeme_hareketi WHERE rezervasyonid = rez_id) IS DISTINCT FROM 0::numeric THEN
        RAISE EXCEPTION 'İptal edilen rezervasyonun net ödemesi sıfır olmalı.';
    END IF;
END;
$$;
ROLLBACK;
