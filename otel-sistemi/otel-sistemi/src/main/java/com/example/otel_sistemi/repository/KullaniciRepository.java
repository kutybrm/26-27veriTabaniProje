package com.example.otel_sistemi.repository;

import com.example.otel_sistemi.entity.Kullanici;
import com.example.otel_sistemi.entity.KullaniciRol;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface KullaniciRepository extends JpaRepository<Kullanici, Integer> {
    Optional<Kullanici> findByEposta(String eposta);

    boolean existsByKullaniciidAndAktifTrueAndRol(Integer kullaniciid, KullaniciRol rol);
}