package com.example.otel_sistemi.controller;

import com.example.otel_sistemi.service.MisafirPortalService;
import com.example.otel_sistemi.service.MisafirPortalService.Kayit;
import org.springframework.http.HttpStatus;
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
}
