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
