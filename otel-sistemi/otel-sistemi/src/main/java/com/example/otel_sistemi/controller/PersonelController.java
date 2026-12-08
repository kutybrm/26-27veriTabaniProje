package com.example.otel_sistemi.controller;

import com.example.otel_sistemi.entity.Personel;
import com.example.otel_sistemi.entity.KullaniciRol;
import java.time.LocalDate;
import com.example.otel_sistemi.service.PersonelService;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.PathVariable;
import java.util.List;

@RestController
@RequestMapping("/api/personeller")
public class PersonelController {

    private final PersonelService personelService;

    public PersonelController(PersonelService personelService) {
        this.personelService = personelService;
    }

    public record HesapliPersonelIstegi(String ad, String soyad, String gorev,
                                       LocalDate isegiristarihi, String eposta, String sifre, KullaniciRol rol) {}

    @PostMapping("/hesapla")
    @ResponseStatus(HttpStatus.CREATED)
    public Personel hesaplaEkle(@RequestBody HesapliPersonelIstegi istek) {
        Personel personel = new Personel();
        personel.setAd(istek.ad());
        personel.setSoyad(istek.soyad());
        personel.setGorev(istek.gorev());
        personel.setIsegiristarihi(istek.isegiristarihi());
        return personelService.hesaplaEkle(personel, istek.eposta(), istek.sifre(), istek.rol());
    }

    @PostMapping({"", "/ekle"})
    public Personel ekle(@RequestBody Personel personel) {
        return personelService.ekle(personel);
    }

    @GetMapping({"", "/hepsi"})
    public List<Personel> tumunuGetir() {
        return personelService.findAll();
    }

    @GetMapping("/{id}")
    public Personel findById(@PathVariable Integer id) {
        return personelService.findById(id);
    }

    @PutMapping("/{id}")
    public Personel guncelle(@PathVariable Integer id, @RequestBody Personel veri, @AuthenticationPrincipal Jwt jwt) {
        return personelService.guncelle(id, veri, Integer.valueOf(jwt.getSubject()));
    }

    @PostMapping("/{id}/devre-disi")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void devreDisiBirak(@PathVariable Integer id, @AuthenticationPrincipal Jwt jwt) {
        personelService.devreDisiBirak(id, Integer.valueOf(jwt.getSubject()));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void sil(@PathVariable Integer id, @AuthenticationPrincipal Jwt jwt) {
        personelService.sil(id, Integer.valueOf(jwt.getSubject()));
    }
}
