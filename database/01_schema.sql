BEGIN;

SET LOCAL search_path TO public;

CREATE TYPE kullanicirol AS ENUM ('Misafir', 'Resepsiyon', 'Yonetici', 'Personel', 'Temizlik', 'Muhasebe');
CREATE TYPE rezervasyondurumu AS ENUM ('Beklemede', 'Onaylandi', 'IptalEdildi', 'Tamamlandi', 'NoShow');
CREATE TYPE odadurumu AS ENUM ('Bos', 'Dolu', 'Temizlikte', 'Bakimda');
CREATE TYPE konaklamadurumu AS ENUM ('Aktif', 'CikisYapildi');
CREATE TYPE odemeyontemi AS ENUM ('Nakit', 'KrediKarti', 'Havale');
CREATE TYPE temizlikdurumu AS ENUM ('Bekliyor', 'DevamEdiyor', 'Tamamlandi');

CREATE TABLE kullanici (
    kullaniciid serial PRIMARY KEY,
    eposta varchar(255) NOT NULL UNIQUE,
    sifrehash varchar(255) NOT NULL,
    rol kullanicirol NOT NULL
);

CREATE INDEX idx_kullanici_eposta ON kullanici (eposta);

CREATE TABLE odatipi (
    tipid serial PRIMARY KEY,
    tipadi varchar(100) NOT NULL,
    kapasite integer NOT NULL
        CONSTRAINT odatipi_kapasite_check CHECK (kapasite > 0),
    temelfiyat numeric(10, 2) NOT NULL
        CONSTRAINT odatipi_temelfiyat_check CHECK (temelfiyat >= 0::numeric),
    odaaciklama text
);

CREATE TABLE oda (
    odaid serial PRIMARY KEY,
    odanumarasi integer NOT NULL UNIQUE,
    tipid integer NOT NULL REFERENCES odatipi,
    kat integer NOT NULL,
    durum odadurumu DEFAULT 'Bos'::odadurumu NOT NULL
);

CREATE INDEX idx_oda_numarasi ON oda (odanumarasi);

CREATE TABLE sezonfiyati (
    sezonfiyatiid serial PRIMARY KEY,
    tipid integer NOT NULL REFERENCES odatipi,
    baslangictarihi date NOT NULL,
    bitistarihi date NOT NULL,
    gecelikfiyat numeric(10, 2) NOT NULL
        CONSTRAINT sezonfiyati_gecelikfiyat_check CHECK (gecelikfiyat >= 0::numeric),
    CONSTRAINT sezonfiyati_check CHECK (bitistarihi > baslangictarihi)
);

CREATE TABLE misafir (
    misafirid serial PRIMARY KEY,
    kullaniciid integer UNIQUE REFERENCES kullanici,
    ad varchar(100) NOT NULL,
    soyad varchar(100) NOT NULL,
    tcno varchar(11) UNIQUE,
    pasaportno varchar(50) UNIQUE,
    telefonno varchar(20) NOT NULL,
    dogumtarihi date
);

CREATE TABLE personel (
    personelid serial PRIMARY KEY,
    kullaniciid integer NOT NULL UNIQUE REFERENCES kullanici,
    ad varchar(100) NOT NULL,
    soyad varchar(100) NOT NULL,
    gorev varchar(100) NOT NULL,
    isegiristarihi date NOT NULL
);

CREATE TABLE rezervasyon (
    rezervasyonid serial PRIMARY KEY,
    misafirid integer NOT NULL REFERENCES misafir,
    odaid integer NOT NULL REFERENCES oda,
    giristarihi date NOT NULL,
    cikistarihi date NOT NULL,
    kisisayisi integer NOT NULL
        CONSTRAINT rezervasyon_kisisayisi_check CHECK (kisisayisi > 0),
    durum rezervasyondurumu DEFAULT 'Beklemede'::rezervasyondurumu NOT NULL,
    olusturmatarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT rezervasyon_check CHECK (cikistarihi > giristarihi)
);

CREATE INDEX idx_rezervasyon_tarihleri ON rezervasyon (giristarihi, cikistarihi);

CREATE TABLE rezervasyonmisafir (
    rezervasyonmisafirid serial PRIMARY KEY,
    rezervasyonid integer NOT NULL REFERENCES rezervasyon ON DELETE CASCADE,
    misafirid integer NOT NULL REFERENCES misafir,
    UNIQUE (rezervasyonid, misafirid)
);

CREATE TABLE temizlikkaydi (
    temizlikkaydiid serial PRIMARY KEY,
    odaid integer NOT NULL REFERENCES oda,
    personelid integer NOT NULL REFERENCES personel,
    temizliktarihi date NOT NULL,
    durum temizlikdurumu DEFAULT 'Bekliyor'::temizlikdurumu NOT NULL
);

CREATE TABLE konaklama (
    konaklamaid serial PRIMARY KEY,
    rezervasyonid integer NOT NULL UNIQUE REFERENCES rezervasyon,
    gercekgiristarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL,
    gercekcikistarihi timestamp,
    personelid integer NOT NULL REFERENCES personel,
    durum konaklamadurumu DEFAULT 'Aktif'::konaklamadurumu NOT NULL
);

CREATE TABLE konaklamaodagecmisi (
    gecmisid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    odaid integer NOT NULL REFERENCES oda,
    baslangictarihi timestamp NOT NULL,
    bitistarihi timestamp
);

CREATE TABLE hizmet (
    hizmetid serial PRIMARY KEY,
    ad varchar(100) NOT NULL,
    birimfiyat numeric(10, 2) NOT NULL
        CONSTRAINT hizmet_birimfiyat_check CHECK (birimfiyat >= 0::numeric),
    aciklama text
);

CREATE TABLE konaklamahizmeti (
    konaklamahizmetiid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    hizmetid integer NOT NULL REFERENCES hizmet,
    adet integer DEFAULT 1 NOT NULL
        CONSTRAINT konaklamahizmeti_adet_check CHECK (adet > 0),
    birimfiyat numeric(10, 2) NOT NULL
        CONSTRAINT konaklamahizmeti_birimfiyat_check CHECK (birimfiyat >= 0::numeric),
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE TABLE odeme (
    odemeid serial PRIMARY KEY,
    konaklamaid integer NOT NULL REFERENCES konaklama,
    tutar numeric(10, 2) NOT NULL
        CONSTRAINT odeme_tutar_check CHECK (tutar > 0::numeric),
    yontem odemeyontemi NOT NULL,
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE TABLE islemlog (
    logid serial PRIMARY KEY,
    kullaniciid integer REFERENCES kullanici,
    tabloadi varchar(100) NOT NULL,
    islemturu varchar(100) NOT NULL,
    aciklama text NOT NULL,
    islemtarihi timestamp DEFAULT CURRENT_TIMESTAMP NOT NULL
);

COMMIT;
