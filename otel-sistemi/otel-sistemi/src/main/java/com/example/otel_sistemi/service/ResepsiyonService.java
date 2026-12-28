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
    public record Hizmet(int id, String ad, BigDecimal birimFiyat) {}
    public record EklenenHizmet(int id, String ad, int adet, BigDecimal birimFiyat) {}
    public record Odeme(int id, BigDecimal tutar, String yontem, LocalDateTime tarih) {}
    public record Hesap(int konaklamaId, String durum, BigDecimal toplam,
                        BigDecimal kalan, BigDecimal iade, List<EklenenHizmet> hizmetler, List<Odeme> odemeler) {}
    private record GirisAdayi(String durum, String odaDurumu, boolean bugun, boolean odaDolu) {}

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
                  AND r.odemesonu IS NULL AND r.durum NOT IN ('IptalEdildi', 'NoShow')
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

    @Transactional
    public int checkIn(int rezervasyonId, int kullaniciId) {
        int personelId = personelId(kullaniciId);

        GirisAdayi aday = jdbc.query("""
                SELECT r.durum::text AS durum, o.durum::text AS oda_durumu,
                       r.giristarihi <= CURRENT_DATE AND r.cikistarihi > CURRENT_DATE AS bugun,
                       EXISTS (
                           SELECT 1 FROM public.konaklama k
                           JOIN public.rezervasyon kr ON kr.rezervasyonid = k.rezervasyonid
                           WHERE k.durum = 'Aktif' AND kr.odaid = r.odaid
                       ) AS oda_dolu
                FROM public.rezervasyon r
                JOIN public.oda o ON o.odaid = r.odaid
                WHERE r.rezervasyonid = ? AND r.odemesonu IS NULL
                FOR UPDATE OF r, o
                """, (rs, row) -> new GirisAdayi(rs.getString("durum"), rs.getString("oda_durumu"),
                rs.getBoolean("bugun"), rs.getBoolean("oda_dolu")), rezervasyonId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Rezervasyon bulunamadı."));
        if (!aday.bugun() || !List.of("Beklemede", "Onaylandi").contains(aday.durum())
                || !"Bos".equals(aday.odaDurumu()) || aday.odaDolu()) {
            throw cakisma("Giriş için rezervasyon tarihini, durumunu ve odanın boş olduğunu kontrol et.");
        }

        List<Integer> kimlikler = jdbc.queryForList("""
                INSERT INTO public.konaklama (rezervasyonid, personelid)
                VALUES (?, ?) ON CONFLICT (rezervasyonid) DO NOTHING
                RETURNING konaklamaid
                """, Integer.class, rezervasyonId, personelId);
        if (kimlikler.isEmpty()) {
            throw cakisma("Bu rezervasyon için zaten konaklama kaydı var.");
        }
        if ("Beklemede".equals(aday.durum())) {
            jdbc.update("UPDATE public.rezervasyon SET durum = 'Onaylandi' WHERE rezervasyonid = ?", rezervasyonId);
        }
        return kimlikler.getFirst();
    }

    @Transactional
    public void temizlikTamamla(int odaNumarasi, int kullaniciId) {
        int personelId = personelId(kullaniciId);
        List<Integer> odalar = jdbc.queryForList("""
                UPDATE public.oda o SET durum = 'Bos'
                WHERE o.odanumarasi = ? AND o.durum = 'Temizlikte'
                  AND NOT EXISTS (
                    SELECT 1 FROM public.konaklama k
                    JOIN public.rezervasyon r ON r.rezervasyonid = k.rezervasyonid
                    WHERE r.odaid = o.odaid AND k.durum = 'Aktif'
                  )
                RETURNING o.odaid
                """, Integer.class, odaNumarasi);
        if (odalar.isEmpty()) {
            throw cakisma("Yalnızca temizlikte olan ve aktif konaklaması bulunmayan oda hazır yapılabilir.");
        }
        jdbc.update("""
                INSERT INTO public.temizlikkaydi (odaid, personelid, temizliktarihi, durum)
                VALUES (?, ?, CURRENT_DATE, 'Tamamlandi')
                """, odalar.getFirst(), personelId);
    }

    private int personelId(int kullaniciId) {
        return jdbc.queryForList(
                "SELECT personelid FROM public.personel WHERE kullaniciid = ?",
                Integer.class, kullaniciId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.FORBIDDEN,
                        "Bu kullanıcı için personel kaydı bulunamadı."));
    }

    public List<Hizmet> hizmetler() {
        return jdbc.query("SELECT hizmetid, ad, birimfiyat FROM public.hizmet ORDER BY ad, hizmetid",
                (rs, row) -> new Hizmet(rs.getInt("hizmetid"), rs.getString("ad"),
                        rs.getBigDecimal("birimfiyat")));
    }

    @Transactional
    public Hesap hizmetEkle(int konaklamaId, int hizmetId, int adet) {
        if (hizmetId < 1 || adet < 1) {
            throw new IllegalArgumentException("Hizmet ve pozitif adet girilmelidir.");
        }
        aktifKonaklamayiKilitle(konaklamaId);
        int satir = jdbc.update("""
                INSERT INTO public.konaklamahizmeti (konaklamaid, hizmetid, adet, birimfiyat)
                SELECT ?, hizmetid, ?, birimfiyat FROM public.hizmet WHERE hizmetid = ?
                """, konaklamaId, adet, hizmetId);
        if (satir == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Ek hizmet bulunamadı.");
        }
        return hesap(konaklamaId);
    }

    @Transactional(readOnly = true)
    public Hesap hesap(int konaklamaId) {
        String durum = konaklamaDurumu(konaklamaId, false);
        List<EklenenHizmet> hizmetler = jdbc.query("""
                SELECT kh.konaklamahizmetiid, h.ad, kh.adet, kh.birimfiyat
                FROM public.konaklamahizmeti kh JOIN public.hizmet h USING (hizmetid)
                WHERE kh.konaklamaid = ? ORDER BY kh.konaklamahizmetiid
                """, (rs, row) -> new EklenenHizmet(rs.getInt("konaklamahizmetiid"),
                rs.getString("ad"), rs.getInt("adet"), rs.getBigDecimal("birimfiyat")), konaklamaId);
        List<Odeme> odemeler = jdbc.query("""
                SELECT odemeid, tutar, yontem::text, islemtarihi
                FROM public.odeme_hareketi JOIN public.konaklama USING (rezervasyonid)
                WHERE konaklamaid = ? ORDER BY islemtarihi, odemeid
                """, (rs, row) -> new Odeme(rs.getInt("odemeid"), rs.getBigDecimal("tutar"),
                rs.getString("yontem"), rs.getObject("islemtarihi", LocalDateTime.class)), konaklamaId);
        BigDecimal toplam = "CikisYapildi".equals(durum) && !odemeler.isEmpty()
                ? odemeler.stream().map(Odeme::tutar).reduce(BigDecimal.ZERO, BigDecimal::add)
                : jdbc.queryForObject("CALL public.pr_konaklama_tutar_hesapla(?, NULL)",
                        (rs, row) -> rs.getBigDecimal("p_toplam_tutar"), konaklamaId);
        BigDecimal fark = toplam.subtract(odemeler.stream().map(Odeme::tutar)
                .reduce(BigDecimal.ZERO, BigDecimal::add));
        return new Hesap(konaklamaId, durum, toplam, fark.max(BigDecimal.ZERO),
                fark.negate().max(BigDecimal.ZERO), hizmetler, odemeler);
    }

    @Transactional
    public Hesap checkOut(int konaklamaId, String yontem) {
        aktifKonaklamayiKilitle(konaklamaId);
        if (hesap(konaklamaId).kalan().signum() == 0) {
            yontem = null;
        } else if (yontem == null || !List.of("Nakit", "KrediKarti", "Havale").contains(yontem)) {
            throw new IllegalArgumentException("Geçerli bir ödeme yöntemi seçilmelidir.");
        }
        Boolean odemeVar = jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM public.odeme WHERE konaklamaid = ?)",
                Boolean.class, konaklamaId);
        if (Boolean.TRUE.equals(odemeVar)) {
            throw cakisma("Konaklamada daha önce kaydedilmiş ödeme var.");
        }
        try {
            jdbc.update("CALL public.sp_checkout_yap(?, CAST(? AS public.odemeyontemi))", konaklamaId, yontem);
        } catch (DataAccessException ex) {
            if (ex.getMostSpecificCause() instanceof SQLException sql
                    && "P0001".equals(sql.getSQLState())) {
                throw cakisma("Check-out tamamlanamadı. Konaklama ve ödeme geri alındı.");
            }
            throw ex;
        }
        jdbc.update("""
                UPDATE public.rezervasyon r SET durum = 'Tamamlandi'
                FROM public.konaklama k
                WHERE r.rezervasyonid = k.rezervasyonid AND k.konaklamaid = ?
                """, konaklamaId);
        return hesap(konaklamaId);
    }

    private String konaklamaDurumu(int konaklamaId, boolean kilitle) {
        String sql = "SELECT durum::text FROM public.konaklama WHERE konaklamaid = ?";
        return jdbc.queryForList(sql + (kilitle ? " FOR UPDATE" : ""),
                String.class, konaklamaId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Konaklama bulunamadı."));
    }

    private void aktifKonaklamayiKilitle(int konaklamaId) {
        if (!"Aktif".equals(konaklamaDurumu(konaklamaId, true))) {
            throw cakisma("İşlem yalnızca aktif konaklamaya yapılabilir.");
        }
    }

    private ResponseStatusException cakisma(String mesaj) {
        return new ResponseStatusException(HttpStatus.CONFLICT, mesaj);
    }
}
