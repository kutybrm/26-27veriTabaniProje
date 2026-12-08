create type kullanicirol as enum ('Misafir', 'Resepsiyon', 'Yonetici', 'Personel', 'Temizlik', 'Muhasebe');

create type rezervasyondurumu as enum ('Beklemede', 'Onaylandi', 'IptalEdildi', 'Tamamlandi', 'NoShow');

create type odadurumu as enum ('Bos', 'Dolu', 'Temizlikte', 'Bakimda');

create type konaklamadurumu as enum ('Aktif', 'CikisYapildi');

create type odemeyontemi as enum ('Nakit', 'KrediKarti', 'Havale');

create type temizlikdurumu as enum ('Bekliyor', 'DevamEdiyor', 'Tamamlandi');

create table kullanici
(
    kullaniciid serial
        primary key,
    eposta      varchar(255) not null
        unique,
    sifrehash   varchar(255) not null,
    rol         kullanicirol not null
);

create index idx_kullanici_eposta
    on kullanici (eposta);

create table odatipi
(
    tipid       serial
        primary key,
    tipadi      varchar(100)   not null,
    kapasite    integer        not null
        constraint odatipi_kapasite_check
            check (kapasite > 0),
    temelfiyat  numeric(10, 2) not null
        constraint odatipi_temelfiyat_check
            check (temelfiyat >= (0)::numeric),
    odaaciklama text
);

create table oda
(
    odaid       serial
        primary key,
    odanumarasi integer                            not null
        unique,
    tipid       integer                            not null
        references odatipi,
    kat         integer                            not null,
    durum       odadurumu default 'Bos'::odadurumu not null
);

create index idx_oda_numarasi
    on oda (odanumarasi);

create table sezonfiyati
(
    sezonfiyatiid   serial
        primary key,
    tipid           integer        not null
        references odatipi,
    baslangictarihi date           not null,
    bitistarihi     date           not null,
    gecelikfiyat    numeric(10, 2) not null
        constraint sezonfiyati_gecelikfiyat_check
            check (gecelikfiyat >= (0)::numeric),
    constraint sezonfiyati_check
        check (bitistarihi > baslangictarihi)
);

create table misafir
(
    misafirid   serial
        primary key,
    kullaniciid integer
        unique
        references kullanici,
    ad          varchar(100) not null,
    soyad       varchar(100) not null,
    tcno        varchar(11)
        unique,
    pasaportno  varchar(50)
        unique,
    telefonno   varchar(20)  not null,
    dogumtarihi date
);

create table personel
(
    personelid     serial
        primary key,
    kullaniciid    integer      not null
        unique
        references kullanici,
    ad             varchar(100) not null,
    soyad          varchar(100) not null,
    gorev          varchar(100) not null,
    isegiristarihi date         not null
);

create table rezervasyon
(
    rezervasyonid   serial
        primary key,
    misafirid       integer                                                  not null
        references misafir,
    odaid           integer                                                  not null
        references oda,
    giristarihi     date                                                     not null,
    cikistarihi     date                                                     not null,
    kisisayisi      integer                                                  not null
        constraint rezervasyon_kisisayisi_check
            check (kisisayisi > 0),
    durum           rezervasyondurumu default 'Beklemede'::rezervasyondurumu not null,
    olusturmatarihi timestamp         default CURRENT_TIMESTAMP              not null,
    constraint rezervasyon_check
        check (cikistarihi > giristarihi)
);

create index idx_rezervasyon_tarihleri
    on rezervasyon (giristarihi, cikistarihi);

create table rezervasyonmisafir
(
    rezervasyonmisafirid serial
        primary key,
    rezervasyonid        integer not null
        references rezervasyon
            on delete cascade,
    misafirid            integer not null
        references misafir,
    unique (rezervasyonid, misafirid)
);

create table temizlikkaydi
(
    temizlikkaydiid serial
        primary key,
    odaid           integer                                           not null
        references oda,
    personelid      integer                                           not null
        references personel,
    temizliktarihi  date                                              not null,
    durum           temizlikdurumu default 'Bekliyor'::temizlikdurumu not null
);

create table konaklama
(
    konaklamaid       serial
        primary key,
    rezervasyonid     integer                                          not null
        unique
        references rezervasyon,
    gercekgiristarihi timestamp       default CURRENT_TIMESTAMP        not null,
    gercekcikistarihi timestamp,
    personelid        integer                                          not null
        references personel,
    durum             konaklamadurumu default 'Aktif'::konaklamadurumu not null
);

create table konaklamaodagecmisi
(
    gecmisid        serial
        primary key,
    konaklamaid     integer   not null
        references konaklama,
    odaid           integer   not null
        references oda,
    baslangictarihi timestamp not null,
    bitistarihi     timestamp
);

create table hizmet
(
    hizmetid   serial
        primary key,
    ad         varchar(100)   not null,
    birimfiyat numeric(10, 2) not null
        constraint hizmet_birimfiyat_check
            check (birimfiyat >= (0)::numeric),
    aciklama   text
);

create table konaklamahizmeti
(
    konaklamahizmetiid serial
        primary key,
    konaklamaid        integer                             not null
        references konaklama,
    hizmetid           integer                             not null
        references hizmet,
    adet               integer   default 1                 not null
        constraint konaklamahizmeti_adet_check
            check (adet > 0),
    birimfiyat         numeric(10, 2)                      not null
        constraint konaklamahizmeti_birimfiyat_check
            check (birimfiyat >= (0)::numeric),
    islemtarihi        timestamp default CURRENT_TIMESTAMP not null
);

create table odeme
(
    odemeid     serial
        primary key,
    konaklamaid integer                             not null
        references konaklama,
    tutar       numeric(10, 2)                      not null
        constraint odeme_tutar_check
            check (tutar > (0)::numeric),
    yontem      odemeyontemi                        not null,
    islemtarihi timestamp default CURRENT_TIMESTAMP not null
);

create table islemlog
(
    logid       serial
        primary key,
    kullaniciid integer
        references kullanici,
    tabloadi    varchar(100)                        not null,
    islemturu   varchar(100)                        not null,
    aciklama    text                                not null,
    islemtarihi timestamp default CURRENT_TIMESTAMP not null
);
