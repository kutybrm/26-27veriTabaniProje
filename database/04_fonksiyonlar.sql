BEGIN;

SET LOCAL search_path TO public;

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

COMMIT;
