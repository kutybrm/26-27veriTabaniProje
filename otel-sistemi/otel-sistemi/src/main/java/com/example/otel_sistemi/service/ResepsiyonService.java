package com.example.otel_sistemi.service;

import java.math.BigDecimal;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import org.springframework.dao.DataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class ResepsiyonService {
    private final JdbcTemplate jdbc;

    public ResepsiyonService(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public record Hareket(int rezervasyonId, Integer konaklamaId, int odaNumarasi,
                          String misafir, LocalDate giris, LocalDate cikis,
                          String rezervasyonDurumu, String konaklamaDurumu, String odaDurumu) {}
    public record GunlukListe(LocalDate tarih, LocalDate bugun, List<Hareket> girisler, List<Hareket> cikislar) {}
    public record MisafirSecenegi(int id, String adSoyad) {}
    public record RezervasyonIstegi(Integer misafirId, Integer odaNumarasi, LocalDate giris, LocalDate cikis, Integer kisiSayisi) {}

    public GunlukListe gunlukListe(LocalDate tarih) {
        LocalDate bugun = jdbc.queryForObject("SELECT CURRENT_DATE", LocalDate.class);
        LocalDate secilenGun = tarih == null ? bugun : tarih;
        List<Hareket> hareketler = jdbc.query("""
                SELECT r.rezervasyonid, k.konaklamaid, o.odanumarasi,
                       m.ad || ' ' || m.soyad AS misafir, r.giristarihi, r.cikistarihi,
                       r.durum::text AS rezervasyon_durumu, k.durum::text AS konaklama_durumu,
                       o.durum::text AS oda_durumu
                FROM public.rezervasyon r
                JOIN public.oda o ON o.odaid = r.odaid
                JOIN public.misafir m ON m.misafirid = r.misafirid
                LEFT JOIN public.konaklama k ON k.rezervasyonid = r.rezervasyonid
                WHERE (r.giristarihi = ? OR r.cikistarihi = ?)
                  AND r.durum NOT IN ('IptalEdildi', 'NoShow')
                ORDER BY o.odanumarasi, r.rezervasyonid
                """, (rs, row) -> new Hareket(rs.getInt("rezervasyonid"),
                rs.getObject("konaklamaid", Integer.class), rs.getInt("odanumarasi"),
                rs.getString("misafir"), rs.getObject("giristarihi", LocalDate.class),
                rs.getObject("cikistarihi", LocalDate.class), rs.getString("rezervasyon_durumu"),
                rs.getString("konaklama_durumu"), rs.getString("oda_durumu")), secilenGun, secilenGun);
        return new GunlukListe(secilenGun, bugun,
                hareketler.stream().filter(h -> h.giris().equals(secilenGun)).toList(),
                hareketler.stream().filter(h -> h.cikis().equals(secilenGun)).toList());
    }

    public List<Hareket> aktifKonaklamalar() {
        return jdbc.query("""
                SELECT r.rezervasyonid, k.konaklamaid, o.odanumarasi, m.ad || ' ' || m.soyad AS misafir,
                       r.giristarihi, r.cikistarihi, r.durum::text AS rezervasyon_durumu,
                       k.durum::text AS konaklama_durumu, o.durum::text AS oda_durumu
                FROM public.konaklama k
                JOIN public.rezervasyon r ON r.rezervasyonid = k.rezervasyonid
                JOIN public.oda o ON o.odaid = r.odaid
                JOIN public.misafir m ON m.misafirid = r.misafirid
                WHERE k.durum = 'Aktif'
                ORDER BY o.odanumarasi, k.konaklamaid
                """, (rs, row) -> new Hareket(rs.getInt("rezervasyonid"),
                rs.getObject("konaklamaid", Integer.class), rs.getInt("odanumarasi"),
                rs.getString("misafir"), rs.getObject("giristarihi", LocalDate.class),
                rs.getObject("cikistarihi", LocalDate.class), rs.getString("rezervasyon_durumu"),
                rs.getString("konaklama_durumu"), rs.getString("oda_durumu")));
    }

    public List<MisafirSecenegi> misafirSecenekleri() {
        return jdbc.query("""
                SELECT misafirid, ad || ' ' || soyad AS ad_soyad
                FROM public.misafir ORDER BY ad, soyad, misafirid
                """, (rs, row) -> new MisafirSecenegi(rs.getInt("misafirid"), rs.getString("ad_soyad")));
    }

    @Transactional
    public int rezervasyonOlustur(RezervasyonIstegi istek) {
        LocalDate bugun = jdbc.queryForObject("SELECT CURRENT_DATE", LocalDate.class);
        if (istek.misafirId() == null || istek.odaNumarasi() == null
                || istek.kisiSayisi() == null || istek.kisiSayisi() < 1
                || istek.giris() == null || istek.cikis() == null
                || istek.giris().isBefore(bugun) || !istek.cikis().isAfter(istek.giris())) {
            throw new IllegalArgumentException("Misafir, oda, kişi sayısı ve geçerli giriş/çıkış tarihleri girilmelidir.");
        }
        try {
            return jdbc.queryForList("""
                    INSERT INTO public.rezervasyon (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum)
                    SELECT m.misafirid, o.odaid, ?, ?, ?, 'Onaylandi'
                    FROM public.oda o
                    JOIN public.odatipi t ON t.tipid = o.tipid
                    JOIN public.misafir m ON m.misafirid = ?
                    WHERE o.odanumarasi = ? AND o.durum <> 'Bakimda' AND t.kapasite >= ?
                    RETURNING rezervasyonid
                    """, Integer.class, istek.giris(), istek.cikis(), istek.kisiSayisi(),
                    istek.misafirId(), istek.odaNumarasi(), istek.kisiSayisi()).stream().findFirst()
                    .orElseThrow(() -> new ResponseStatusException(HttpStatus.BAD_REQUEST, "Misafir veya uygun oda bulunamadı."));
        } catch (DataAccessException ex) {
            if (ex.getMostSpecificCause() instanceof SQLException sql
                    && ("23P01".equals(sql.getSQLState())
                        || ("P0001".equals(sql.getSQLState())
                            && sql.getMessage().contains("Bu oda belirtilen tarihlerde dolu")))) {
                throw cakisma("Oda bu tarihlerde dolu.");
            }
            throw ex;
        }
    }

    private ResponseStatusException cakisma(String mesaj) {
        return new ResponseStatusException(HttpStatus.CONFLICT, mesaj);
    }
}
