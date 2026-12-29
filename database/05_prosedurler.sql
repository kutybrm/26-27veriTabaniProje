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
$procedure$;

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
$procedure$;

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
$procedure$;
