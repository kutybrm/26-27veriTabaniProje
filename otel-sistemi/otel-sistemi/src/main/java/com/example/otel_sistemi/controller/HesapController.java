package com.example.otel_sistemi.controller;

import java.time.LocalDate;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api")
public class HesapController {
    private final JdbcTemplate db;
    private final PasswordEncoder encoder;

    public HesapController(JdbcTemplate db, PasswordEncoder encoder) {
        this.db = db;
        this.encoder = encoder;
    }

    @GetMapping("/musaitlik")
    public List<Map<String,Object>> musaitlik(@RequestParam LocalDate giris,
            @RequestParam LocalDate cikis, @RequestParam int kisi) {
        if (kisi < 1 || giris.isBefore(db.queryForObject("SELECT CURRENT_DATE", LocalDate.class))
                || !cikis.isAfter(giris)) {
            throw new IllegalArgumentException("Tarih aralığını ve kişi sayısını kontrol edin.");
        }
        return db.queryForList("""
                SELECT t.tipid, t.tipadi, t.kapasite, t.temelfiyat, count(*) AS adet
                FROM public.odatipi t
                CROSS JOIN LATERAL public.sp_bos_odalari_getir(?, ?, t.tipid) b
                JOIN public.oda o ON o.odanumarasi = b.odanumarasi
                WHERE t.kapasite >= ? AND o.durum <> 'Bakimda'
                GROUP BY t.tipid ORDER BY t.temelfiyat, t.tipid
                """, giris, cikis, kisi);
    }

    @GetMapping("/profil")
    public Map<String,Object> profil(@AuthenticationPrincipal Jwt jwt) {
        return db.queryForMap("""
                SELECT k.eposta, k.rol::text AS rol, coalesce(m.ad,p.ad) AS ad,
                       coalesce(m.soyad,p.soyad) AS soyad, m.telefonno AS telefon
                FROM public.kullanici k
                LEFT JOIN public.misafir m ON m.kullaniciid=k.kullaniciid AND k.rol='Misafir'
                LEFT JOIN public.personel p ON p.kullaniciid=k.kullaniciid AND k.rol<>'Misafir'
                WHERE k.kullaniciid=?
                """, Integer.parseInt(jwt.getSubject()));
    }

    public record Bilgiler(String ad, String soyad, String telefon, String eposta, String sifre) {}

    private String alan(String s, int limit) {
        if (s == null || s.isBlank() || s.strip().length() > limit)
            throw new IllegalArgumentException("Profil alanlarını kontrol edin.");
        return s.strip();
    }

    @PutMapping("/profil")
    @Transactional
    public Map<String,Object> kaydet(@AuthenticationPrincipal Jwt jwt, @RequestBody Bilgiler veri) {
        int id = Integer.parseInt(jwt.getSubject());
        String hash = db.queryForObject("SELECT sifrehash FROM public.kullanici WHERE kullaniciid=? FOR UPDATE",
                String.class, id);
        if (veri.sifre() == null || !encoder.matches(veri.sifre(), hash))
            throw new IllegalArgumentException("Mevcut şifre hatalı.");
        String email = alan(veri.eposta(), 255).toLowerCase(Locale.ROOT);
        if (!email.matches("[^\\s@]+@[^\\s@]+\\.[^\\s@]+"))
            throw new IllegalArgumentException("Geçerli bir e-posta girin.");
        try {
            Map<String,Object> mevcut = profil(jwt);
            db.update("UPDATE public.kullanici SET eposta=? WHERE kullaniciid=?", email, id);
            if ("Misafir".equals(mevcut.get("rol"))) {
                db.update("UPDATE public.misafir SET ad=?, soyad=?, telefonno=?, eposta=? WHERE kullaniciid=?",
                        alan(veri.ad(),100), alan(veri.soyad(),100), alan(veri.telefon(),20), email, id);
            } else if (mevcut.get("ad") != null) {
                db.update("UPDATE public.personel SET ad=?, soyad=? WHERE kullaniciid=?",
                        alan(veri.ad(),100), alan(veri.soyad(),100), id);
            }
            return profil(jwt);
        } catch (DuplicateKeyException ex) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Bu e-posta zaten kayıtlı.");
        }
    }
}
