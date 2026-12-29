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

CREATE OR REPLACE FUNCTION public.fn_fiyat_sabitle(p_id integer, p_eski boolean)
RETURNS void LANGUAGE plpgsql SET search_path TO public AS $$
DECLARE
    teklif numeric;
    gercek numeric;
    baslangic date;
    sure integer;
BEGIN
    SELECT r.odemeteklifi,r.giristarihi,r.cikistarihi-r.giristarihi
    INTO teklif,baslangic,sure FROM rezervasyon r WHERE r.rezervasyonid=p_id;
    INSERT INTO rezervasyongecesi(rezervasyonid,gece,fiyat)
    SELECT p_id,baslangic+n,COALESCE(s.gecelikfiyat,t.temelfiyat)
    FROM rezervasyon r JOIN oda o USING(odaid) JOIN odatipi t USING(tipid)
    CROSS JOIN generate_series(0,sure-1) n
    LEFT JOIN sezonfiyati s ON s.tipid=t.tipid AND baslangic+n BETWEEN s.baslangictarihi AND s.bitistarihi
    WHERE r.rezervasyonid=p_id;

    IF teklif IS NOT NULL THEN
        SELECT sum(fiyat) INTO gercek FROM rezervasyongecesi WHERE rezervasyonid=p_id;
        IF gercek <> teklif THEN
            IF NOT p_eski THEN
                RAISE EXCEPTION 'Fiyat değişti. Lütfen özeti yeniden açın.' USING ERRCODE='P0001';
            END IF;
            -- Eski kayıtta yalnız toplam biliniyorsa kuruş kaybetmeden paylaştır.
            UPDATE rezervasyongecesi SET fiyat =
                round(teklif*(gece-baslangic+1)/sure,2)-round(teklif*(gece-baslangic)/sure,2)
            WHERE rezervasyonid=p_id;
        END IF;
    END IF;
END;
$$;

-- Yalnızca önceki sürümden gelen açık kayıtların eksik tarifelerini oluştur.
DO $$
DECLARE rid integer;
BEGIN
    FOR rid IN SELECT r.rezervasyonid FROM public.rezervasyon r
        WHERE r.durum IN ('Beklemede','Onaylandi') AND NOT EXISTS
        (SELECT 1 FROM public.rezervasyongecesi g WHERE g.rezervasyonid=r.rezervasyonid)
        FOR UPDATE
    LOOP
        PERFORM public.fn_fiyat_sabitle(rid,true);
    END LOOP;
END;
$$;

-- Aktif hesap, bugün çıkış yapılırsa ödenecek tutarı gösterir.
-- Giriş ve çıkış aynı gün ise en az bir gece alınır.
CREATE OR REPLACE FUNCTION public.sp_konaklama_tutar_hesapla(p_konaklama_id integer)
RETURNS numeric
LANGUAGE plpgsql
SET search_path TO public
AS $$
DECLARE
    v_giris date;
    v_cikis date;
    v_tip_id integer;
    v_rez integer;
    v_oda_tutari numeric;
    v_hizmet_tutari numeric;
BEGIN
    SELECT
        k.gercekgiristarihi::date,
        GREATEST(k.gercekgiristarihi::date + 1, COALESCE(k.gercekcikistarihi::date, CURRENT_DATE)),
        o.tipid, r.rezervasyonid
    INTO v_giris, v_cikis, v_tip_id, v_rez
    FROM konaklama k
    JOIN rezervasyon r USING (rezervasyonid)
    JOIN oda o USING (odaid)
    WHERE k.konaklamaid = p_konaklama_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Konaklama bulunamadı. ID: %', p_konaklama_id;
    END IF;

    SELECT COALESCE(SUM(COALESCE(g.fiyat, s.gecelikfiyat, t.temelfiyat)), 0)
    INTO v_oda_tutari
    FROM odatipi t
    CROSS JOIN generate_series(0, v_cikis - v_giris - 1) AS geceler(gun)
    LEFT JOIN rezervasyongecesi g ON g.rezervasyonid=v_rez AND g.gece=v_giris+geceler.gun
    LEFT JOIN sezonfiyati s ON s.tipid = t.tipid
        AND v_giris + geceler.gun BETWEEN s.baslangictarihi AND s.bitistarihi
    WHERE t.tipid = v_tip_id;

    SELECT COALESCE(SUM(adet * birimfiyat), 0)
    INTO v_hizmet_tutari
    FROM konaklamahizmeti
    WHERE konaklamaid = p_konaklama_id;

    RETURN v_oda_tutari + v_hizmet_tutari;
END;
$$;
