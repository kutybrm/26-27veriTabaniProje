package com.example.otel_sistemi.repository;

import com.example.otel_sistemi.entity.Personel;
import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;

public interface PersonelRepository extends JpaRepository<Personel,Integer> {
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<Personel> findByPersonelid(Integer personelid);
}
