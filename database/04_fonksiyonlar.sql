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
