package com.example.otel_sistemi.controller;

import com.example.otel_sistemi.entity.Oda;
import com.example.otel_sistemi.service.OdaService;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/odalar")
public class OdaController {
    private final OdaService odaService;

    public OdaController(OdaService odaService) {
        this.odaService = odaService;
    }

    @PostMapping({"", "/ekle"})
    public Oda ekle(@RequestBody Oda oda) {
        return odaService.ekle(oda);
    }

    @GetMapping({"", "/hepsi"})
    public List<Oda> tumunuGetir() {
        return odaService.findAll();
    }

    @GetMapping("/{id}")
    public Oda findById(@PathVariable Integer id) {
        return odaService.findById(id);
    }

    @PutMapping("/{id}")
    public Oda guncelle(@PathVariable Integer id, @RequestBody Oda veri) {
        return odaService.guncelle(id, veri);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void sil(@PathVariable Integer id) {
        odaService.sil(id);
    }
}
