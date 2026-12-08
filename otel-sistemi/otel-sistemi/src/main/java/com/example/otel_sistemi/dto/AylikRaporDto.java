package com.example.otel_sistemi.dto;

import java.math.BigDecimal;

public record AylikRaporDto(
        int raporyili,
        int raporayi,
        long doluOdaGecesi,
        long toplamOdaGecesi,
        BigDecimal dolulukYuzdesi,
        BigDecimal ayliktoplamgelir
) {
}