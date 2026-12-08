package com.example.otel_sistemi.service;

import com.example.otel_sistemi.entity.Personel;
import com.example.otel_sistemi.entity.Kullanici;
import com.example.otel_sistemi.entity.KullaniciRol;
import com.example.otel_sistemi.repository.KullaniciRepository;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.security.crypto.password.PasswordEncoder;
import com.example.otel_sistemi.repository.PersonelRepository;
import jakarta.persistence.EntityNotFoundException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;

@Service
public class PersonelService {
    private final PersonelRepository personelRepository;

    private final KullaniciRepository kullaniciRepository;
    private final PasswordEncoder passwordEncoder;

    public PersonelService(PersonelRepository personelRepository,
                           KullaniciRepository kullaniciRepository, PasswordEncoder passwordEncoder) {
        this.personelRepository = personelRepository;
        this.kullaniciRepository = kullaniciRepository;
        this.passwordEncoder = passwordEncoder;
    }

    @Transactional
    public Personel hesaplaEkle(Personel personel, String eposta, String sifre, KullaniciRol rol) {
        String adres = eposta == null ? "" : eposta.strip().toLowerCase(Locale.ROOT);
        if (adres.length() > 255 || !adres.matches("[^\\s@]+@[^\\s@]+\\.[^\\s@]+")) {
            throw new IllegalArgumentException("Geçerli bir e-posta girilmelidir.");
        }
        if (sifre == null || sifre.isBlank() || sifre.length() < 8
                || sifre.getBytes(StandardCharsets.UTF_8).length > 72) {
            throw new IllegalArgumentException("Şifre en az 8 karakter ve en fazla 72 bayt olmalıdır.");
        }
        if (rol == null || rol == KullaniciRol.Misafir || rol == KullaniciRol.Yonetici) {
            throw new IllegalArgumentException("Geçerli bir personel rolü seçilmelidir.");
        }

        Kullanici kullanici = new Kullanici();
        kullanici.setEposta(adres);
        kullanici.setRol(rol);
        kullanici.setSifrehash(passwordEncoder.encode(sifre));
        personel.setKullanici(kullaniciRepository.save(kullanici));
        return ekle(personel);
    }

    public List<Personel> findAll() {
        return personelRepository.findAll();
    }

    public Personel save(Personel personel) {
        return ekle(personel);
    }

    @Transactional
    public Personel ekle(Personel personel) {
        if (personel != null && personel.getPersonelid() != null) {
            throw new IllegalArgumentException("Yeni personel için ID gönderilmez.");
        }
        return kaydet(personel, true);
    }

    private Personel kaydet(Personel personel, boolean yeniBaglanti) {
        if (personel == null) {
            throw new IllegalArgumentException("Kayıt bilgileri boş olamaz.");
        }
        if (personel.getKullanici() == null || personel.getKullanici().getKullaniciid() == null
                || personel.getKullanici().getKullaniciid() <= 0) {
            throw new IllegalArgumentException("Geçerli bir kullanıcı belirtilmelidir.");
        }
        Kullanici hesap = kullaniciRepository.findById(personel.getKullanici().getKullaniciid())
                .orElseThrow(() -> new EntityNotFoundException("Kullanıcı bulunamadı."));
        if (hesap.getRol() == KullaniciRol.Misafir) {
            throw new IllegalArgumentException("Misafir hesabı personele bağlanamaz.");
        }
        if (yeniBaglanti && !hesap.isAktif()) {
            throw new IllegalArgumentException("Erişimi kapalı hesap personele bağlanamaz.");
        }
        personel.setKullanici(hesap);
        if (personel.getAd() == null || personel.getAd().trim().isEmpty()) {
            throw new IllegalArgumentException("Ad boş bırakılamaz.");
        }
        if (personel.getSoyad() == null || personel.getSoyad().trim().isEmpty()) {
            throw new IllegalArgumentException("Soyad boş bırakılamaz.");
        }
        if (personel.getGorev() == null || personel.getGorev().trim().isEmpty()) {
            throw new IllegalArgumentException("Görev boş bırakılamaz.");
        }
        if (personel.getIsegiristarihi() == null) {
            throw new IllegalArgumentException("İşe giriş tarihi boş bırakılamaz.");
        }
        personel.setAd(personel.getAd().trim());
        personel.setSoyad(personel.getSoyad().trim());
        personel.setGorev(personel.getGorev().trim());
        if (personel.getAd().length() > 100 || personel.getSoyad().length() > 100
                || personel.getGorev().length() > 100) {
            throw new IllegalArgumentException("Personel alanları 100 karakteri aşamaz.");
        }
        return personelRepository.save(personel);
    }

    public Personel findById(Integer id) {
        if (id == null || id <= 0) {
            throw new IllegalArgumentException("Geçersiz ID değeri.");
        }
        return personelRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException("Personel bulunamadı. ID: " + id));
    }

    @Transactional
    public Personel guncelle(Integer id, Personel veri, Integer yoneticiId) {
        if (veri == null || veri.getKullanici() == null || veri.getKullanici().getKullaniciid() == null) {
            throw new IllegalArgumentException("Geçerli bir kullanıcı belirtilmelidir.");
        }
        Personel mevcut = kilitle(id);
        Kullanici eskiHesap = mevcut.getKullanici();
        boolean hesapDegisti = !eskiHesap.getKullaniciid().equals(veri.getKullanici().getKullaniciid());
        if (hesapDegisti) {
            erisimiKapat(eskiHesap, yoneticiId);
        }
        veri.setPersonelid(id);
        return kaydet(veri, hesapDegisti);
    }

    @Transactional
    public void devreDisiBirak(Integer id, Integer yoneticiId) {
        erisimiKapat(kilitle(id).getKullanici(), yoneticiId);
    }

    @Transactional
    public void sil(Integer id, Integer yoneticiId) {
        Personel personel = kilitle(id);
        erisimiKapat(personel.getKullanici(), yoneticiId);
        personelRepository.delete(personel);
    }

    private Personel kilitle(Integer id) {
        if (id == null || id <= 0) {
            throw new IllegalArgumentException("Geçersiz ID değeri.");
        }
        return personelRepository.findByPersonelid(id)
                .orElseThrow(() -> new EntityNotFoundException("Personel bulunamadı. ID: " + id));
    }

    private void erisimiKapat(Kullanici hesap, Integer yoneticiId) {
        if (hesap.getKullaniciid().equals(yoneticiId)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Kendi yönetici hesabını etkisizleştiremezsin.");
        }
        hesap.devreDisiBirak();
    }
}
