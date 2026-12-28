package com.example.otel_sistemi.config;

import java.security.SecureRandom;
import java.util.Base64;
import java.util.List;
import com.example.otel_sistemi.entity.KullaniciRol;
import com.example.otel_sistemi.repository.KullaniciRepository;
import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtEncoder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;
import org.springframework.security.oauth2.server.resource.authentication.JwtGrantedAuthoritiesConverter;
import org.springframework.security.web.SecurityFilterChain;

@Configuration
public class SecurityConfig {
    public static final String JWT_ISSUER = "otel-sistemi";

    @Bean
    SecretKey jwtSecretKey(@Value("${otel.jwt.secret:}") String secret) {
        byte[] key;
        if (secret.isBlank()) {
            key = new byte[32];
            new SecureRandom().nextBytes(key);
        } else {
            key = Base64.getDecoder().decode(secret);
            if (key.length < 32) {
                throw new IllegalArgumentException("JWT anahtarı en az 32 bayt olmalıdır.");
            }
        }
        return new SecretKeySpec(key, "HmacSHA256");
    }

    @Bean
    JwtEncoder jwtEncoder(SecretKey key) {
        return NimbusJwtEncoder.withSecretKey(key).algorithm(MacAlgorithm.HS256).build();
    }

    @Bean
    JwtDecoder jwtDecoder(SecretKey key, KullaniciRepository kullanicilar) {
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withSecretKey(key)
                .macAlgorithm(MacAlgorithm.HS256).build();
        OAuth2TokenValidator<Jwt> zamanVeYayinlayan = JwtValidators.createDefaultWithIssuer(JWT_ISSUER);
        decoder.setJwtValidator(jwt -> {
            OAuth2TokenValidatorResult sonuc = zamanVeYayinlayan.validate(jwt);
            if (sonuc.hasErrors()) return sonuc;
            List<String> roller = jwt.getClaimAsStringList("roller");
            if (roller != null && roller.size() == 1 && aktifHesap(jwt.getSubject(), roller.getFirst(), kullanicilar)) {
                return OAuth2TokenValidatorResult.success();
            }
            return OAuth2TokenValidatorResult.failure(
                    new OAuth2Error("invalid_token", "Kullanıcı erişimi artık geçerli değil.", null));
        });
        return decoder;
    }

    private boolean aktifHesap(String id, String rol, KullaniciRepository kullanicilar) {
        int kullaniciId;
        KullaniciRol kullaniciRol;
        try {
            kullaniciId = Integer.parseInt(id);
            kullaniciRol = KullaniciRol.valueOf(rol);
        } catch (IllegalArgumentException ex) {
            return false;
        }
        return kullanicilar.existsByKullaniciidAndAktifTrueAndRol(kullaniciId, kullaniciRol);
    }

    @Bean
    PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(12);
    }

    @Bean
    SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
        JwtGrantedAuthoritiesConverter roles = new JwtGrantedAuthoritiesConverter();
        roles.setAuthoritiesClaimName("roller");
        roles.setAuthorityPrefix("ROLE_");

        JwtAuthenticationConverter converter = new JwtAuthenticationConverter();
        converter.setJwtGrantedAuthoritiesConverter(roles);

        http.csrf(AbstractHttpConfigurer::disable)
                .sessionManagement(session ->
                        session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(HttpMethod.GET, "/", "/index.html", "/misafir.html", "/misafir.js", "/misafir.css",
                                "/resepsiyon.html", "/resepsiyon.js", "/yonetici.html", "/yonetici.js", "/yonetici.css", "/otel.css", "/portal.js", "/standart.jpg", "/deluxe.jpg", "/suit.jpg").permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/auth/giris", "/api/misafir/kayit").permitAll()
                        .requestMatchers(HttpMethod.GET, "/api/musaitlik", "/hesap.js").permitAll()
                        .requestMatchers("/api/profil").authenticated()
                        .requestMatchers("/api/misafir/**").hasRole("Misafir")
                        .requestMatchers("/api/resepsiyon/**").hasAnyRole("Resepsiyon", "Yonetici")
                        .requestMatchers(HttpMethod.POST, "/api/odemeler", "/api/odemeler/**",
                                "/api/konaklamalar", "/api/konaklamalar/**",
                                "/api/konaklama-hizmetleri", "/api/konaklama-hizmetleri/**")
                        .hasRole("Yonetici")
                        .requestMatchers(HttpMethod.POST,
                                "/api/kullanicilar", "/api/kullanicilar/**",
                                "/api/islem-loglari", "/api/islem-loglari/**").denyAll()
                        .requestMatchers(HttpMethod.GET, "/api/islemler/bos-odalar")
                        .hasAnyRole("Misafir", "Resepsiyon", "Yonetici")
                        .requestMatchers(HttpMethod.GET,
                                "/api/islemler/gunluk-hareketlilik",
                                "/api/islemler/oda-durumlari",
                                "/api/islemler/konaklama-tutari/*")
                        .hasAnyRole("Resepsiyon", "Yonetici")
                        .requestMatchers(HttpMethod.POST, "/api/islemler/checkout")
                        .hasAnyRole("Resepsiyon", "Yonetici")
                        .requestMatchers("/api/misafirler", "/api/misafirler/**",
                                "/api/rezervasyonlar", "/api/rezervasyonlar/**",
                                "/api/konaklamalar", "/api/konaklamalar/**",
                                "/api/konaklama-hizmetleri", "/api/konaklama-hizmetleri/**",
                                "/api/odemeler", "/api/odemeler/**")
                        .hasAnyRole("Resepsiyon", "Yonetici")
                        .requestMatchers("/api/**").hasRole("Yonetici")
                        .anyRequest().denyAll())
                .oauth2ResourceServer(oauth ->
                        oauth.jwt(jwt -> jwt.jwtAuthenticationConverter(converter)));
        return http.build();
    }
}
