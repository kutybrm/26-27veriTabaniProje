package com.example.otel_sistemi.service;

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
    private final JdbcTemplate jdbc;
    private final PasswordEncoder passwordEncoder;

    public MisafirPortalService(JdbcTemplate jdbc, PasswordEncoder passwordEncoder) {
        this.jdbc = jdbc;
        this.passwordEncoder = passwordEncoder;
    }

    public record Kayit(String eposta, String sifre, String ad, String soyad, String telefon,
                       String tcNo, String pasaportNo, LocalDate dogumTarihi) {}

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
