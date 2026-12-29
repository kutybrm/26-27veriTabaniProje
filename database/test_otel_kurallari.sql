-- 07 örnek verisi olan ayrı test veritabanı içindir. Kimlik dizileri ilerleyebilir.
BEGIN;
SET LOCAL search_path TO public;
DO $$
DECLARE
    tip int; tek int; oda_id int; eski int; rez int; kon int;
    m int := (SELECT min(misafirid) FROM misafir);
    yil int := extract(year FROM CURRENT_DATE);
    ay int := extract(month FROM CURRENT_DATE);
    dolu bigint; toplam bigint; oran numeric; net numeric; ilk numeric;
BEGIN
    IF to_regclass('idx_misafir_eposta') IS NULL OR to_regclass('idx_oda_numarasi') IS NULL
       OR to_regclass('idx_rezervasyon_tarihleri') IS NULL THEN
        RAISE EXCEPTION 'Zorunlu indeks eksik';
    END IF;
    INSERT INTO odatipi(tipadi,kapasite,temelfiyat) VALUES ('Test-2',2,100) RETURNING tipid INTO tip;
    INSERT INTO odatipi(tipadi,kapasite,temelfiyat) VALUES ('Test-1',1,100) RETURNING tipid INTO tek;
    INSERT INTO oda(odanumarasi,tipid,kat) VALUES (9903,tip,1) RETURNING odaid INTO oda_id;
    INSERT INTO sezonfiyati(tipid,baslangictarihi,bitistarihi,gecelikfiyat)
    VALUES (tip,CURRENT_DATE-1,CURRENT_DATE,150);
    BEGIN
        INSERT INTO rezervasyon(misafirid,odaid,giristarihi,cikistarihi,kisisayisi,durum)
        VALUES(m,oda_id,CURRENT_DATE,CURRENT_DATE+1,3,'Beklemede');
        RAISE EXCEPTION 'Kapasite aşımı kabul edildi';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    INSERT INTO rezervasyon(misafirid,odaid,giristarihi,cikistarihi,kisisayisi,durum)
    VALUES(m,oda_id,CURRENT_DATE-2,CURRENT_DATE,2,'IptalEdildi') RETURNING rezervasyonid INTO eski;
    INSERT INTO rezervasyon(misafirid,odaid,giristarihi,cikistarihi,kisisayisi,durum,odemeteklifi)
    VALUES(m,oda_id,CURRENT_DATE-2,CURRENT_DATE,2,'Onaylandi',250) RETURNING rezervasyonid INTO rez;
    UPDATE rezervasyon SET durum='NoShow' WHERE rezervasyonid=eski;
    BEGIN
        UPDATE rezervasyon SET durum='Onaylandi' WHERE rezervasyonid=eski;
        RAISE EXCEPTION 'Çakışan kayıt etkinleşti' USING ERRCODE='P0004';
    EXCEPTION WHEN SQLSTATE 'P0001' OR exclusion_violation THEN NULL;
    END;
    BEGIN
        UPDATE odatipi SET kapasite=1 WHERE tipid=tip;
        RAISE EXCEPTION 'Kapasite düşürüldü';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE oda SET tipid=tek WHERE odaid=oda_id;
        RAISE EXCEPTION 'Küçük odaya geçildi';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF EXISTS(SELECT FROM vw_gunluk_hareketlilik WHERE odanumarasi=9903) THEN
        RAISE EXCEPTION 'Girişsiz çıkış listelendi';
    END IF;
    SELECT ayliktoplamgelir INTO ilk FROM sp_aylik_rapor(yil,ay);
    INSERT INTO demo_odeme(rezervasyonid,tutar) VALUES(rez,250);
    UPDATE odatipi SET temelfiyat=180 WHERE tipid=tip;
    UPDATE sezonfiyati SET gecelikfiyat=240 WHERE tipid=tip;
    INSERT INTO konaklama(rezervasyonid,personelid,gercekgiristarihi)
    SELECT rez,min(personelid),CURRENT_DATE-2 FROM personel RETURNING konaklamaid INTO kon;
    IF sp_konaklama_tutar_hesapla(kon) IS DISTINCT FROM 250::numeric OR
       (SELECT count(*) FROM vw_gunluk_hareketlilik WHERE odanumarasi=9903 AND islemturu='Çıkış Yapacak') <> 1 THEN
        RAISE EXCEPTION 'Fiyat veya aktif çıkış yanlış';
    END IF;
    CALL sp_checkout_yap(kon,'Nakit');
    IF EXISTS(SELECT FROM vw_gunluk_hareketlilik WHERE odanumarasi=9903)
       OR EXISTS(SELECT FROM odeme WHERE konaklamaid=kon)
       OR (SELECT durum FROM rezervasyon WHERE rezervasyonid=rez) IS DISTINCT FROM 'Tamamlandi' THEN
        RAISE EXCEPTION 'Çıkış sonucu hatalı';
    END IF;
    CALL pr_aylik_rapor(yil,ay,dolu,toplam,oran,net);
    IF net IS DISTINCT FROM ilk+250 OR net IS DISTINCT FROM
       (SELECT ayliktoplamgelir FROM sp_aylik_rapor(yil,ay)) THEN
        RAISE EXCEPTION 'Aylık net gelir hatalı';
    END IF;
    UPDATE demo_odeme SET iade=50,iadetarihi=CURRENT_TIMESTAMP WHERE rezervasyonid=rez;
    IF (SELECT ayliktoplamgelir FROM sp_aylik_rapor(yil,ay)) IS DISTINCT FROM ilk+200 THEN
        RAISE EXCEPTION 'İade düşülmedi';
    END IF;
END;
$$;
ROLLBACK;
