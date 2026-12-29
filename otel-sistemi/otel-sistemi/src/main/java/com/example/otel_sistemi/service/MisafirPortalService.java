package com.example.otel_sistemi.service;

import java.math.BigDecimal;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Locale;

import org.springframework.dao.DataAccessException;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
public class MisafirPortalService {
    private static final String REZERVASYONLAR = """
            SELECT r.rezervasyonid, o.odanumarasi, r.giristarihi, r.cikistarihi,
                   r.kisisayisi, r.durum::text, o.kat, t.tipadi, r.olusturmatarihi,
                   m.ad || ' ' || m.soyad AS misafir,
                   r.odemesonu, r.odemeteklifi, d.tutar AS online, d.iade,
                   (SELECT SUM(p.tutar) FROM public.odeme_hareketi p
                    WHERE p.rezervasyonid = r.rezervasyonid) AS odenen
            FROM public.rezervasyon r
            LEFT JOIN public.demo_odeme d USING (rezervasyonid)
            JOIN public.misafir m ON m.misafirid = r.misafirid
            JOIN public.oda o ON o.odaid = r.odaid
            JOIN public.odatipi t ON t.tipid = o.tipid
            WHERE m.kullaniciid = ?
            """;

    private static final RowMapper<RezervasyonOzeti> REZERVASYON_MAPPER = (rs, row) ->
            new RezervasyonOzeti(rs.getInt("rezervasyonid"), rs.getInt("odanumarasi"),
                    rs.getObject("giristarihi", LocalDate.class),
                    rs.getObject("cikistarihi", LocalDate.class),
                    rs.getInt("kisisayisi"), rs.getString("durum"),
                    rs.getInt("kat"), rs.getString("tipadi"), rs.getString("misafir"),
                    rs.getObject("olusturmatarihi", LocalDateTime.class), rs.getBigDecimal("odenen"),
                    rs.getObject("odemesonu", java.time.OffsetDateTime.class), rs.getBigDecimal("odemeteklifi"),
                    rs.getBigDecimal("online"), rs.getBigDecimal("iade"));

    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;

    public MisafirPortalService(JdbcTemplate jdbc, PasswordEncoder passwordEncoder) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
    }

    public record Kayit(String eposta, String sifre, String ad, String soyad, String telefon,
                       String tcNo, String pasaportNo, LocalDate dogumTarihi) {}
    public record YeniRezervasyon(Integer odaNumarasi, LocalDate giris, LocalDate cikis,
                                  Integer kisiSayisi, BigDecimal beklenenToplam, Boolean online) {}
    public record FiyatKalemi(String tarife, long gece, BigDecimal fiyat, BigDecimal tutar) {}
    public record FiyatOzeti(long gece, List<FiyatKalemi> kalemler, BigDecimal toplam) {}
    public record RezervasyonOzeti(int id, int odaNumarasi, LocalDate giris, LocalDate cikis,
                                  int kisiSayisi, String durum, int kat, String odaTipi, String misafir,
                                  LocalDateTime olusturma, BigDecimal odenen,
                                  java.time.OffsetDateTime odemeSonu, BigDecimal odemeTeklifi,
                                  BigDecimal onlineTutar, BigDecimal iade) {}
    public record Olanak(String ad, String aciklama, java.math.BigDecimal fiyat) {}
    public record OdaTipiOzeti(int id, String ad, int kapasite, java.math.BigDecimal fiyat, String aciklama) {}
    public record KonaklamaOzeti(int rezervasyonId, int odaNumarasi, LocalDateTime giris,
                                LocalDateTime cikis) {}

    @Transactional
    public void kayitOl(Kayit kayit) {
        String eposta = zorunlu(kayit.eposta(), 255, "E-posta").toLowerCase(Locale.ROOT);
        if (!eposta.matches("[^\\s@]+@[^\\s@]+\\.[^\\s@]+")) {
            throw new IllegalArgumentException("Geçerli bir e-posta girilmelidir.");
        }
        String sifre = kayit.sifre();
        if (sifre == null || sifre.isBlank() || sifre.length() < 8
                || sifre.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw new IllegalArgumentException("Şifre en az 8 karakter ve en fazla 72 bayt olmalıdır.");
        }
        String ad = zorunlu(kayit.ad(), 100, "Ad");
        String soyad = zorunlu(kayit.soyad(), 100, "Soyad");
        String telefon = zorunlu(kayit.telefon(), 20, "Telefon");
        String tcNo = istegeBagli(kayit.tcNo(), 11, "TC no");
        String pasaport = istegeBagli(kayit.pasaportNo(), 50, "Pasaport no");
        if ((tcNo == null && pasaport == null) || (tcNo != null && !tcNo.matches("[0-9]{11}"))) {
            throw new IllegalArgumentException("11 haneli TC no veya pasaport numarası girilmelidir.");
        }
        if (kayit.dogumTarihi() == null || kayit.dogumTarihi().isAfter(LocalDate.now())) {
            throw new IllegalArgumentException("Geçerli doğum tarihi girilmelidir.");
        }
        try {
            Integer kullaniciId = jdbc.queryForObject("""
                    INSERT INTO public.kullanici (eposta, sifrehash, rol)
                    VALUES (?, ?, 'Misafir')
                    RETURNING kullaniciid
                    """, Integer.class, eposta, passwordEncoder.encode(sifre));
            jdbc.update("""
                    INSERT INTO public.misafir (kullaniciid, ad, soyad, telefonno, tcno, pasaportno, dogumtarihi, eposta)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """, kullaniciId, ad, soyad, telefon, tcNo, pasaport, kayit.dogumTarihi(), eposta);
        } catch (DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "E-posta veya kimlik bilgisi zaten kayıtlı.");
        }
    }

    public List<RezervasyonOzeti> rezervasyonlar(int kullaniciId) {
        return jdbc.query(REZERVASYONLAR + " ORDER BY r.giristarihi DESC, r.rezervasyonid DESC",
                REZERVASYON_MAPPER, kullaniciId);
    }

    public RezervasyonOzeti rezervasyon(int kullaniciId, int rezervasyonId) {
        return jdbc.query(REZERVASYONLAR + " AND r.rezervasyonid = ?",
                REZERVASYON_MAPPER, kullaniciId, rezervasyonId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Rezervasyon bulunamadı."));
    }

    public FiyatOzeti fiyatOzeti(YeniRezervasyon istek) {
        if (istek.odaNumarasi() == null || istek.kisiSayisi() == null || istek.kisiSayisi() < 1
                || istek.giris() == null || istek.cikis() == null
                || istek.giris().isBefore(LocalDate.now()) || !istek.cikis().isAfter(istek.giris())) {
            throw new IllegalArgumentException("Oda, kişi sayısı ve geçerli giriş/çıkış tarihleri girilmelidir.");
        }
        long gece = ChronoUnit.DAYS.between(istek.giris(), istek.cikis());
        // Sezonun son günü dahil, rezervasyonun çıkış günü hariçtir.
        record Tarife(BigDecimal temel, BigDecimal sezon, long gece) {}
        List<Tarife> tarifeler = jdbc.query("""
                SELECT t.temelfiyat, s.gecelikfiyat,
                       LEAST(s.bitistarihi, ?::date - 1) - GREATEST(s.baslangictarihi, ?::date) + 1 AS gece
                FROM public.oda o JOIN public.odatipi t USING (tipid)
                LEFT JOIN public.sezonfiyati s ON s.tipid = t.tipid
                    AND s.baslangictarihi < ? AND s.bitistarihi >= ?
                WHERE o.odanumarasi = ? AND o.durum <> 'Bakimda' AND t.kapasite >= ?
                ORDER BY s.baslangictarihi
                """, (rs, row) -> new Tarife(rs.getBigDecimal("temelfiyat"),
                        rs.getBigDecimal("gecelikfiyat"), rs.getLong("gece")),
                istek.cikis(), istek.giris(), istek.cikis(), istek.giris(), istek.odaNumarasi(), istek.kisiSayisi());
        if (tarifeler.isEmpty()) throw new IllegalArgumentException("Bu oda seçilen kişi sayısı için uygun değil.");
        List<FiyatKalemi> kalemler = new ArrayList<>();
        long normal = gece;
        for (Tarife tarife : tarifeler) {
            if (tarife.sezon() == null) continue;
            normal -= tarife.gece();
            kalemler.add(new FiyatKalemi("Sezon", tarife.gece(), tarife.sezon(),
                    tarife.sezon().multiply(BigDecimal.valueOf(tarife.gece()))));
        }
        if (normal > 0) {
            BigDecimal temel = tarifeler.getFirst().temel();
            kalemler.addFirst(new FiyatKalemi("Temel", normal, temel, temel.multiply(BigDecimal.valueOf(normal))));
        }
        BigDecimal toplam = kalemler.stream().map(FiyatKalemi::tutar).reduce(BigDecimal.ZERO, BigDecimal::add);
        return new FiyatOzeti(gece, kalemler, toplam);
    }

    @Transactional
    public RezervasyonOzeti rezervasyonOlustur(int kullaniciId, YeniRezervasyon istek) {
        FiyatOzeti ozet = fiyatOzeti(istek);
        boolean online = Boolean.TRUE.equals(istek.online());
        if ((online && (istek.beklenenToplam() == null || ozet.toplam().signum() <= 0))
                || (istek.beklenenToplam() != null && ozet.toplam().compareTo(istek.beklenenToplam()) != 0)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Fiyat değişti. Lütfen özeti yeniden açın.");
        }
        List<Integer> ids;
        try {
            ids = jdbc.queryForList("""
                    INSERT INTO public.rezervasyon
                        (misafirid, odaid, giristarihi, cikistarihi, kisisayisi, durum, odemesonu, odemeteklifi)
                    SELECT m.misafirid, o.odaid, ?, ?, ?, 'Beklemede',
                           CASE WHEN ? THEN CURRENT_TIMESTAMP + interval '30 minutes' END, ?
                    FROM public.misafir m
                    JOIN public.oda o ON o.odanumarasi = ?
                    JOIN public.odatipi t ON t.tipid = o.tipid
                    WHERE m.kullaniciid = ? AND o.durum <> 'Bakimda' AND t.kapasite >= ?
                    RETURNING rezervasyonid
                    """, Integer.class, istek.giris(), istek.cikis(), istek.kisiSayisi(),
                    online, ozet.toplam(), istek.odaNumarasi(), kullaniciId, istek.kisiSayisi());
        } catch (DataAccessException ex) {
            if (ex.getMostSpecificCause() instanceof SQLException fiyat
                    && "P0001".equals(fiyat.getSQLState()) && fiyat.getMessage().contains("Fiyat değişti")) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Fiyat değişti. Lütfen özeti yeniden açın.");
            }
            if (ex.getMostSpecificCause() instanceof SQLException sql
                    && ("23P01".equals(sql.getSQLState())
                        || ("P0001".equals(sql.getSQLState())
                            && sql.getMessage().contains("Bu oda belirtilen tarihlerde dolu")))) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "Oda bu tarihlerde dolu.");
            }
            throw ex;
        }
        if (ids.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Misafir profili veya uygun oda bulunamadı.");
        }
        return rezervasyon(kullaniciId, ids.getFirst());
    }

    @org.springframework.scheduling.annotation.Scheduled(fixedDelay = 10000)
    public void suresiDolanlariBirak() {
        jdbc.update("""
                UPDATE public.rezervasyon SET durum = 'IptalEdildi'
                WHERE odemesonu <= CURRENT_TIMESTAMP AND durum = 'Beklemede'
                """);
    }

    @Transactional
    public RezervasyonOzeti demoOdeme(int kullaniciId, int id, boolean basarili) {
        // Tek atomik geçiş aynı isteğin ikinci kez işlenmesini önler.
        int satir = jdbc.update("""
                UPDATE public.rezervasyon r SET odemesonu = NULL,
                    durum = CAST(? AS public.rezervasyondurumu)
                FROM public.misafir m
                WHERE m.misafirid = r.misafirid AND m.kullaniciid = ? AND r.rezervasyonid = ?
                    AND r.durum = 'Beklemede' AND r.odemesonu > clock_timestamp()
                    AND NOT EXISTS (SELECT 1 FROM public.konaklama k WHERE k.rezervasyonid = r.rezervasyonid)
                """, basarili ? "Onaylandi" : "IptalEdildi", kullaniciId, id);
        if (satir == 0) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Ödeme süresi doldu veya işlem kapandı.");
        }
        if (basarili) {
            jdbc.update("""
                    INSERT INTO public.demo_odeme (rezervasyonid, tutar)
                    SELECT rezervasyonid, odemeteklifi FROM public.rezervasyon WHERE rezervasyonid = ?
                    """, id);
        }
        return rezervasyon(kullaniciId, id);
    }

    @Transactional
    public RezervasyonOzeti rezervasyonIptal(int kullaniciId, int rezervasyonId) {
        int satir = jdbc.update("""
                UPDATE public.rezervasyon r SET durum = 'IptalEdildi'
                FROM public.misafir m
                WHERE m.misafirid = r.misafirid AND m.kullaniciid = ?
                  AND r.rezervasyonid = ?
                  AND r.durum IN ('Beklemede', 'Onaylandi')
                  AND r.giristarihi >= CURRENT_DATE
                  AND NOT EXISTS (
                    SELECT 1 FROM public.konaklama k WHERE k.rezervasyonid = r.rezervasyonid
                  )
                """, kullaniciId, rezervasyonId);
        RezervasyonOzeti sonuc = rezervasyon(kullaniciId, rezervasyonId);
        if (satir == 0 && !"IptalEdildi".equals(sonuc.durum())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Bu rezervasyon iptal edilemez.");
        }
        return sonuc;
    }

    public List<Olanak> olanaklar() {
        return jdbc.query("SELECT ad, aciklama, birimfiyat FROM public.hizmet ORDER BY ad, hizmetid",
                (rs, row) -> new Olanak(rs.getString("ad"), rs.getString("aciklama"),
                        rs.getBigDecimal("birimfiyat")));
    }

    public List<OdaTipiOzeti> odaTipleri() {
        return jdbc.query("SELECT tipid, tipadi, kapasite, temelfiyat, odaaciklama FROM public.odatipi ORDER BY tipadi, tipid",
                (rs, row) -> new OdaTipiOzeti(rs.getInt("tipid"), rs.getString("tipadi"), rs.getInt("kapasite"),
                        rs.getBigDecimal("temelfiyat"), rs.getString("odaaciklama")));
    }

    public List<KonaklamaOzeti> konaklamaGecmisi(int kullaniciId) {
        return jdbc.query("""
                SELECT r.rezervasyonid, o.odanumarasi, k.gercekgiristarihi, k.gercekcikistarihi
                FROM public.konaklama k
                JOIN public.rezervasyon r ON r.rezervasyonid = k.rezervasyonid
                JOIN public.misafir m ON m.misafirid = r.misafirid
                JOIN public.oda o ON o.odaid = r.odaid
                WHERE m.kullaniciid = ? AND k.durum = 'CikisYapildi'
                  AND k.gercekcikistarihi <= CURRENT_TIMESTAMP
                ORDER BY k.gercekcikistarihi DESC, k.konaklamaid DESC
                """, (rs, row) -> new KonaklamaOzeti(rs.getInt("rezervasyonid"),
                rs.getInt("odanumarasi"), rs.getObject("gercekgiristarihi", LocalDateTime.class),
                rs.getObject("gercekcikistarihi", LocalDateTime.class)), kullaniciId);
    }

    private String zorunlu(String deger, int uzunluk, String alan) {
        if (deger == null || deger.isBlank() || deger.trim().length() > uzunluk) {
            throw new IllegalArgumentException(alan + " boş olamaz veya " + uzunluk + " karakteri aşamaz.");
        }
        return deger.trim();
    }

    private String istegeBagli(String deger, int uzunluk, String alan) {
        return deger == null || deger.isBlank() ? null : zorunlu(deger, uzunluk, alan);
    }
}
