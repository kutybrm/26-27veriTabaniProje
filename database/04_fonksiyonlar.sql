create function sp_bos_odalari_getir(p_giris date, p_cikis date, p_tip_id integer)
    returns table (odanumarasi integer, kat integer, tipadi character varying)
    language plpgsql
as
$$
begin
    return query
    select o.odanumarasi, o.kat, ot.tipadi::varchar
    from oda o
    join odatipi ot on o.tipid = ot.tipid
    where o.tipid = p_tip_id
      and o.odaid not in (
          select r.odaid
          from rezervasyon r
          where r.durum in ('Beklemede', 'Onaylandi')
            and r.giristarihi < p_cikis
            and r.cikistarihi > p_giris
      );
end;
$$;

alter function sp_bos_odalari_getir(date, date, integer) owner to postgres;

create function sp_konaklama_tutar_hesapla(p_konaklama_id integer) returns numeric
    language plpgsql
as
$$
declare
    v_toplam_oda_tutari numeric(10, 2) := 0;
    v_hizmet_tutari numeric(10, 2) := 0;
    v_oda_tip_id integer;
    v_giris date;
    v_cikis date;
    v_gun date;
    v_gunluk_fiyat numeric(10, 2);
begin
    select r.giristarihi, r.cikistarihi, o.tipid
    into v_giris, v_cikis, v_oda_tip_id
    from konaklama k
    join rezervasyon r on k.rezervasyonid = r.rezervasyonid
    join oda o on r.odaid = o.odaid
    where k.konaklamaid = p_konaklama_id;

    v_gun := v_giris;
    while v_gun < v_cikis loop
        select coalesce(
            (select gecelikfiyat
             from sezonfiyati
             where tipid = v_oda_tip_id
               and v_gun >= baslangictarihi and v_gun <= bitistarihi
             limit 1),
            (select temelfiyat from odatipi where tipid = v_oda_tip_id)
        ) into v_gunluk_fiyat;

        v_toplam_oda_tutari := v_toplam_oda_tutari + v_gunluk_fiyat;
        v_gun := v_gun + 1;
    end loop;

    select coalesce(sum(adet * birimfiyat), 0)
    into v_hizmet_tutari
    from konaklamahizmeti
    where konaklamaid = p_konaklama_id;

    return v_toplam_oda_tutari + v_hizmet_tutari;
end;
$$;

alter function sp_konaklama_tutar_hesapla(integer) owner to postgres;

create function sp_aylik_rapor(p_yil integer, p_ay integer)
    returns table (raporyili integer, raporayi integer, toplamrezervasyonsayisi bigint, ayliktoplamgelir numeric)
    language plpgsql
as
$$
begin
    return query
    select p_yil as raporyili,
           p_ay as raporayi,
           (select count(*)
            from rezervasyon
            where extract(year from giristarihi) = p_yil
              and extract(month from giristarihi) = p_ay) as toplamrezervasyonsayisi,
           coalesce((select sum(tutar)
                     from odeme
                     where extract(year from islemtarihi) = p_yil
                       and extract(month from islemtarihi) = p_ay), 0.00) as ayliktoplamgelir;
end;
$$;

alter function sp_aylik_rapor(integer, integer) owner to postgres;
