create procedure sp_checkout_yap(in p_konaklama_id integer, in p_odeme_yontemi odemeyontemi)
    language plpgsql
as
$$
declare
    v_toplam_tutar numeric(10, 2);
begin
    select sp_konaklama_tutar_hesapla(p_konaklama_id) into v_toplam_tutar;

    update konaklama
    set durum = 'CikisYapildi',
        gercekcikistarihi = current_timestamp
    where konaklamaid = p_konaklama_id and durum = 'Aktif';

    if not found then
        raise exception 'Aktif bir konaklama bulunamadı veya zaten çıkış yapılmış!';
    end if;

    insert into odeme (konaklamaid, tutar, yontem)
    values (p_konaklama_id, v_toplam_tutar, p_odeme_yontemi);
exception
    when others then
        raise exception 'Check out işlemi sırasında hata oluştu bundan ötürü sistem eski haline döndürüldü. Hata: %', sqlerrm;
end;
$$;

alter procedure sp_checkout_yap(integer, odemeyontemi) owner to postgres;
