package com.example.otel_sistemi.controller;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import com.example.otel_sistemi.service.ResepsiyonService;
import com.example.otel_sistemi.service.ResepsiyonService.GunlukListe;
import com.example.otel_sistemi.service.ResepsiyonService.Hareket;
import com.example.otel_sistemi.service.ResepsiyonService.Hesap;
import com.example.otel_sistemi.service.ResepsiyonService.Hizmet;
import com.example.otel_sistemi.service.ResepsiyonService.MisafirSecenegi;
import com.example.otel_sistemi.service.ResepsiyonService.RezervasyonIstegi;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/resepsiyon")
public class ResepsiyonController {
    private final ResepsiyonService service;

    public ResepsiyonController(ResepsiyonService service) {
        this.service = service;
    }

    public record HizmetIstegi(int hizmetId, int adet) {}
    public record CikisIstegi(String yontem) {}

    @GetMapping("/gunluk")
    public GunlukListe gunluk(@RequestParam(required = false) LocalDate tarih) {
        return service.gunlukListe(tarih);
    }

    @GetMapping("/aktif")
    public List<Hareket> aktif() {
        return service.aktifKonaklamalar();
    }

    @GetMapping("/misafirler")
    public List<MisafirSecenegi> misafirler() {
        return service.misafirSecenekleri();
    }

    @PostMapping("/rezervasyonlar")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Integer> rezervasyonOlustur(@RequestBody RezervasyonIstegi istek) {
        return Map.of("rezervasyonId", service.rezervasyonOlustur(istek));
    }

    @PostMapping("/rezervasyonlar/{id}/check-in")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Integer> checkIn(@PathVariable int id, @AuthenticationPrincipal Jwt jwt) {
        return Map.of("konaklamaId", service.checkIn(id, Integer.parseInt(jwt.getSubject())));
    }

    @PostMapping("/odalar/{odaNumarasi}/temizlik-tamamla")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void temizlikTamamla(@PathVariable int odaNumarasi, @AuthenticationPrincipal Jwt jwt) {
        service.temizlikTamamla(odaNumarasi, Integer.parseInt(jwt.getSubject()));
    }

    @GetMapping("/hizmetler")
    public List<Hizmet> hizmetler() {
        return service.hizmetler();
    }

    @GetMapping("/konaklamalar/{id}/hesap")
    public Hesap hesap(@PathVariable int id) {
        return service.hesap(id);
    }

    @PostMapping("/konaklamalar/{id}/hizmetler")
    @ResponseStatus(HttpStatus.CREATED)
    public Hesap hizmetEkle(@PathVariable int id, @RequestBody HizmetIstegi istek) {
        return service.hizmetEkle(id, istek.hizmetId(), istek.adet());
    }

    @PostMapping("/konaklamalar/{id}/check-out")
    public Hesap checkOut(@PathVariable int id, @RequestBody CikisIstegi istek) {
        return service.checkOut(id, istek.yontem());
    }
}
