package com.example.otel_sistemi.controller;

import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api")
public class PortalController {
    private final JdbcTemplate db;

    public PortalController(JdbcTemplate db) {
        this.db = db;
    }

    @GetMapping("/resepsiyon/konuklar")
    public List<Map<String,Object>> konuklar() {
        return db.queryForList("""
            SELECT r.rezervasyonid AS id, r.misafirid, o.odanumarasi AS oda,
                   m.ad || ' ' || m.soyad AS ad, r.kisisayisi AS kisi,
                   r.giristarihi::text AS giris, r.cikistarihi::text AS cikis, r.durum::text AS durum,
                   array_to_string(array(SELECT rm.misafirid FROM rezervasyonmisafir rm
                       WHERE rm.rezervasyonid=r.rezervasyonid AND rm.misafirid<>r.misafirid), ',') AS ek
            FROM rezervasyon r JOIN oda o USING (odaid) JOIN misafir m USING (misafirid)
            ORDER BY r.giristarihi DESC, r.rezervasyonid DESC
            """);
    }

    public record Konuk(int rezervasyon, int misafir) {}

    @PostMapping("/resepsiyon/konuklar")
    @Transactional
    public void ekle(@RequestBody Konuk k) {
        db.queryForList("SELECT rezervasyonid FROM rezervasyon WHERE rezervasyonid=? FOR UPDATE", k.rezervasyon());
        int sonuc = db.update("""
            INSERT INTO rezervasyonmisafir(rezervasyonid, misafirid)
            SELECT r.rezervasyonid, m.misafirid FROM rezervasyon r JOIN misafir m ON m.misafirid=?
            WHERE r.rezervasyonid=? AND r.misafirid<>m.misafirid AND r.durum IN ('Beklemede','Onaylandi')
              AND r.kisisayisi > 1 + (SELECT count(*) FROM rezervasyonmisafir rm
                WHERE rm.rezervasyonid=r.rezervasyonid AND rm.misafirid<>r.misafirid)
            ON CONFLICT DO NOTHING
            """, k.misafir(), k.rezervasyon());
        if (sonuc != 1) throw new IllegalArgumentException("Misafir eklenemedi. Kaydı ve kişi sayısını kontrol edin.");
    }

    @GetMapping("/resepsiyon/oda-gecmisi")
    public List<Map<String,Object>> gecmis() {
        return db.queryForList("""
            SELECT k.konaklamaid AS id, r.rezervasyonid AS rezervasyon, m.ad || ' ' || m.soyad AS ad,
                   o.odanumarasi AS oda, g.gecmisid,
                   k.gercekgiristarihi::text AS baslangic, k.gercekcikistarihi::text AS bitis,
                   coalesce(g.baslangictarihi,k.gercekgiristarihi)::text AS giris,
                   coalesce(g.bitistarihi,k.gercekcikistarihi)::text AS cikis
            FROM konaklama k JOIN rezervasyon r USING (rezervasyonid) JOIN misafir m USING (misafirid)
            LEFT JOIN konaklamaodagecmisi g USING (konaklamaid)
            JOIN oda o ON o.odaid=coalesce(g.odaid,r.odaid) ORDER BY giris DESC
            """);
    }

    @GetMapping("/satislar")
    public List<Map<String,Object>> satislar() {
        return db.queryForList("""
            SELECT p.odemeid AS id, p.islemtarihi::text AS tarih, p.tutar, p.yontem::text AS yontem,
                   k.konaklamaid, r.rezervasyonid, o.odanumarasi AS oda, m.ad || ' ' || m.soyad AS ad,
                   k.gercekgiristarihi::text AS giris, k.gercekcikistarihi::text AS cikis,
                   (SELECT string_agg(h.ad || ' × ' || s.adet || ' (' || s.birimfiyat*s.adet || ' TL)', ', ')
                    FROM konaklamahizmeti s JOIN hizmet h USING (hizmetid)
                    WHERE s.konaklamaid=k.konaklamaid) AS hizmet
            FROM odeme_hareketi p JOIN rezervasyon r USING (rezervasyonid)
            LEFT JOIN konaklama k USING (rezervasyonid)
            JOIN oda o USING (odaid) JOIN misafir m USING (misafirid)
            ORDER BY p.islemtarihi DESC, p.odemeid DESC
            """);
    }
}
