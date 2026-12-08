package com.example.otel_sistemi.controller;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import com.example.otel_sistemi.config.SecurityConfig;
import com.example.otel_sistemi.entity.Kullanici;
import com.example.otel_sistemi.repository.KullaniciRepository;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private static final int TOKEN_SECONDS = 1800;

    private final KullaniciRepository repository;
    private final PasswordEncoder passwordEncoder;
    private final JwtEncoder jwtEncoder;
    private final String dummyHash;

    public AuthController(KullaniciRepository repository,
                          PasswordEncoder passwordEncoder, JwtEncoder jwtEncoder) {
        this.repository = repository;
        this.passwordEncoder = passwordEncoder;
        this.jwtEncoder = jwtEncoder;
        this.dummyHash = passwordEncoder.encode(java.util.UUID.randomUUID().toString());
    }

    public record GirisIstegi(String eposta, String sifre) {}

    @PostMapping("/giris")
    public ResponseEntity<?> giris(@RequestBody GirisIstegi istek) {
        if (istek.eposta() == null || istek.eposta().isBlank()
                || istek.eposta().length() > 255
                || istek.sifre() == null || istek.sifre().isBlank()
                || istek.sifre().getBytes(StandardCharsets.UTF_8).length > 72) {
            return ResponseEntity.badRequest()
                    .body(Map.of("mesaj", "Geçerli e-posta ve şifre girilmelidir."));
        }

        Kullanici kullanici = repository.findByEposta(istek.eposta().trim()).orElse(null);
        String storedHash = kullanici == null ? "" : kullanici.getSifrehash();
        boolean validHash = storedHash.matches("\\$2[aby]\\$[0-9]{2}\\$[./A-Za-z0-9]{53}");
        boolean matches = passwordEncoder.matches(istek.sifre(), validHash ? storedHash : dummyHash);
        if (!validHash || !matches || !kullanici.isAktif()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(Map.of("mesaj", "E-posta veya şifre hatalı."));
        }

        Instant simdi = Instant.now();
        String rol = kullanici.getRol().name();
        JwtClaimsSet claims = JwtClaimsSet.builder()
                .issuer(SecurityConfig.JWT_ISSUER)
                .subject(kullanici.getKullaniciid().toString())
                .issuedAt(simdi)
                .expiresAt(simdi.plusSeconds(TOKEN_SECONDS))
                .claim("roller", List.of(rol))
                .build();

        String token = jwtEncoder.encode(JwtEncoderParameters.from(
                JwsHeader.with(MacAlgorithm.HS256).build(), claims
        )).getTokenValue();

        return ResponseEntity.ok(Map.of(
                "token", token, "tokenTuru", "Bearer",
                "gecerlilikSaniye", TOKEN_SECONDS, "rol", rol
        ));
    }
}
