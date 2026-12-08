package com.example.otel_sistemi.controller;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

import com.example.otel_sistemi.service.ResepsiyonService;
import com.example.otel_sistemi.service.ResepsiyonService.GunlukListe;
import com.example.otel_sistemi.service.ResepsiyonService.Hareket;
import com.example.otel_sistemi.service.ResepsiyonService.MisafirSecenegi;
import com.example.otel_sistemi.service.ResepsiyonService.RezervasyonIstegi;
import org.springframework.http.HttpStatus;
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

}
