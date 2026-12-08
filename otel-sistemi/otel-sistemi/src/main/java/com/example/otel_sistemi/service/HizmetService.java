package com.example.otel_sistemi.service;

import com.example.otel_sistemi.entity.Hizmet;
import com.example.otel_sistemi.repository.HizmetRepository;
import jakarta.persistence.EntityNotFoundException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.util.List;

@Service
public class HizmetService {
    private final HizmetRepository hizmetRepository;

    public HizmetService(HizmetRepository hizmetRepository) {
        this.hizmetRepository = hizmetRepository;
    }

    public Hizmet hizmetEkle(Hizmet hizmet) {
        if (hizmet == null) {
            throw new IllegalArgumentException("Hizmet bilgileri boş olamaz.");
        }
        if (hizmet.getAd() == null || hizmet.getAd().trim().isEmpty()) {
            throw new IllegalArgumentException("Hizmet adı boş bırakılamaz.");
        }
        if (hizmet.getBirimfiyat() == null || hizmet.getBirimfiyat().compareTo(BigDecimal.ZERO) < 0) {
            throw new IllegalArgumentException("Birim fiyat boş veya negatif olamaz.");
        }

        return hizmetRepository.save(hizmet);
    }

    public List<Hizmet> findAll() {
        return hizmetRepository.findAll();
    }

    public Hizmet findById(Integer id) {
        if (id == null || id <= 0) {
            throw new IllegalArgumentException("Geçersiz ID değeri.");
        }
        return hizmetRepository.findById(id)
                .orElseThrow(() -> new EntityNotFoundException("Hizmet bulunamadı. ID: " + id));
    }

    @Transactional
    public Hizmet guncelle(Integer id, Hizmet veri) {
        if (veri == null) {
            throw new IllegalArgumentException("Kayıt bilgileri boş olamaz.");
        }
        findById(id);
        veri.setHizmetid(id);
        return hizmetEkle(veri);
    }

    @Transactional
    public void sil(Integer id) {
        hizmetRepository.delete(findById(id));
    }
}
