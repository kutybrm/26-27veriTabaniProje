package com.example.otel_sistemi.controller;

import java.util.List;

import com.example.otel_sistemi.service.MisafirPortalService;
import com.example.otel_sistemi.service.MisafirPortalService.Kayit;
import com.example.otel_sistemi.service.MisafirPortalService.KonaklamaOzeti;
import com.example.otel_sistemi.service.MisafirPortalService.OdaTipiOzeti;
import com.example.otel_sistemi.service.MisafirPortalService.RezervasyonOzeti;
import com.example.otel_sistemi.service.MisafirPortalService.YeniRezervasyon;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/misafir")
public class MisafirPortalController {
    private final MisafirPortalService service;

    public MisafirPortalController(MisafirPortalService service) {
        this.service = service;
    }

    @PostMapping("/kayit")
    @ResponseStatus(HttpStatus.CREATED)
    public void kayitOl(@RequestBody Kayit kayit) {
        service.kayitOl(kayit);
    }

    @GetMapping("/rezervasyonlar")
    public List<RezervasyonOzeti> rezervasyonlar(@AuthenticationPrincipal Jwt jwt) {
        return service.rezervasyonlar(Integer.parseInt(jwt.getSubject()));
    }

    @GetMapping("/rezervasyonlar/{id}")
    public RezervasyonOzeti rezervasyon(@AuthenticationPrincipal Jwt jwt, @PathVariable int id) {
        return service.rezervasyon(Integer.parseInt(jwt.getSubject()), id);
    }

    @PostMapping("/rezervasyon-ozeti")
    public MisafirPortalService.FiyatOzeti fiyatOzeti(@RequestBody YeniRezervasyon istek) {
        return service.fiyatOzeti(istek);
    }

    @PostMapping("/rezervasyonlar")
    @ResponseStatus(HttpStatus.CREATED)
    public RezervasyonOzeti olustur(@AuthenticationPrincipal Jwt jwt, @RequestBody YeniRezervasyon istek) {
        return service.rezervasyonOlustur(Integer.parseInt(jwt.getSubject()), istek);
    }

    public record DemoOdeme(Boolean basarili) {}

    @PostMapping("/rezervasyonlar/{id}/demo-odeme")
    public RezervasyonOzeti ode(@AuthenticationPrincipal Jwt jwt, @PathVariable int id,
                                @RequestBody DemoOdeme istek) {
        if (istek.basarili() == null) throw new IllegalArgumentException("Demo sonucunu seçin.");
        return service.demoOdeme(Integer.parseInt(jwt.getSubject()), id, istek.basarili());
    }

    @PostMapping("/rezervasyonlar/{id}/iptal")
    public RezervasyonOzeti iptal(@AuthenticationPrincipal Jwt jwt, @PathVariable int id) {
        return service.rezervasyonIptal(Integer.parseInt(jwt.getSubject()), id);
    }

    @GetMapping("/olanaklar")
    public List<MisafirPortalService.Olanak> olanaklar() {
        return service.olanaklar();
    }

    @GetMapping("/oda-tipleri")
    public List<OdaTipiOzeti> odaTipleri() {
        return service.odaTipleri();
    }

    @GetMapping("/konaklama-gecmisi")
    public List<KonaklamaOzeti> gecmis(@AuthenticationPrincipal Jwt jwt) {
        return service.konaklamaGecmisi(Integer.parseInt(jwt.getSubject()));
    }
}
