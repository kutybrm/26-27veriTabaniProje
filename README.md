# Otel Rezervasyon ve Konaklama Yönetim Sistemi

Veritabanı Yönetimi dersi için hazırlanan tek bir otelin rezervasyon, giriş çıkış, ek hizmet, ödeme, oda temizliği ve raporlama işlemlerini kapsayan uygulama.

**Grup üyeleri:** Ahmet Kutay Bayram (455134), Ahmet Civan Orhan (455130)

## Kullanılan Teknolojiler

- **Veritabanı:** PostgreSQL, PL/pgSQL
- **Backend:** Java 21, Spring Boot 4.1.2, Maven Wrapper, Spring Data JPA, JDBC, Spring Security (JWT)
- **Arayüz:** HTML, CSS ve JavaScript
- **API testleri:** Postman

## Yerel Kurulum

Java 21 ve PostgreSQL gerekir. PostgreSQL servisini başlatıp terminali proje klasöründe açın. Windows’ta `psql` ve `createdb` komutları için PostgreSQL’in `bin` klasörü `PATH`’te olmalı.

### 1. Veritabanı

Aşağıdaki komutlar macOS, Linux ve Windows PowerShell’de aynıdır. `otel_proje` zaten varsa ve boşsa `createdb` satırını atlayın. PostgreSQL kullanıcı adınız farklıysa `postgres` değerini değiştirin.

```sh
createdb -h localhost -U postgres otel_proje
psql -h localhost -U postgres -d otel_proje -f database/kurulum.sql
```

Hazır oda, misafir ve rezervasyon kayıtlarıyla denemek için boş şemada [örnek veri dosyasını](database/07_ornek_veri.sql) bir kez çalıştırın.

```sh
psql -h localhost -U postgres -d otel_proje -v ON_ERROR_STOP=1 -f database/07_ornek_veri.sql
```

Daha önce 08 sürümüne kadar kurulmuş bir veritabanında uygulamayı yeniden başlatmadan önce yalnızca ödeme güncellemesini çalıştırın.

```sh
psql -h localhost -U postgres -d otel_proje -v ON_ERROR_STOP=1 -f database/09_demo_odeme.sql
```

#### Demo ödemeyi deneme

Kart bilgisi alınmaz ve para transferi yapılmaz. Demo işlemleri yerel satış listesine ve aylık ciroya dahildir.

1. Misafir olarak bugünden yarına boş bir oda seçin. Özette **Otelde öde** çıkışta tahsilat yapar. **Online öde** odayı 30 dakika ayırır ve sunucunun hesapladığı oda tutarını sabitler.
2. **Daha sonra öde** ile pencereyi kapatıp rezervasyon listesinden **Ödemeye dön** seçeneğini deneyin. Başarısız ödeme odayı serbest bırakır. Süresi dolan işlemler en geç bir sonraki 10 saniyelik kontrolde iptal edilir.
3. Ödemeyi onaylayıp resepsiyondan giriş yapın. Bir gecelik tutar değişmediyse kalan sıfırdır. Ek hizmet eklediğinizde yalnızca fark tahsil edilir. Çıkışta fiilî gece sayısı ve geçerli tarifeler esas alınır. Fazla ödeme otomatik iade edilir.
4. Giriş öncesi iptal edilen online rezervasyonun tamamı iade edilir. Yönetici panelinde **Satışlar ve ödemeler** altında **Online (demo)** ve **Online iade** filtrelerini kontrol edin. İade, yapıldığı ayda eksi tutar olarak görünür.

### 2. Yönetici Hesabı

Örnek e-posta adresini değiştirin. Yönetici parolası en az 8 karakter, en fazla 72 bayt olmalı.

**macOS / Linux**

```bash
export OTEL_YONETICI_EPOSTA='yonetici@example.com'
printf 'Yönetici parolası: '
read -rs OTEL_YONETICI_PAROLA
printf '\n'
export OTEL_YONETICI_PAROLA

psql -h localhost -U postgres -d otel_proje -v ON_ERROR_STOP=1 -f database/yonetici_olustur.sql
unset OTEL_YONETICI_PAROLA
```

**Windows PowerShell**

```powershell
$env:OTEL_YONETICI_EPOSTA = 'yonetici@example.com'
$env:OTEL_YONETICI_PAROLA = [System.Net.NetworkCredential]::new('', (Read-Host 'Yönetici parolası' -AsSecureString)).Password

psql -h localhost -U postgres -d otel_proje -v ON_ERROR_STOP=1 -f database/yonetici_olustur.sql
Remove-Item Env:OTEL_YONETICI_PAROLA
```

### 3. Uygulamayı Başlatma

Varsayılan bağlantı `localhost:5432/otel_proje`, varsayılan kullanıcı `postgres`. Bunları `OTEL_DB_URL` ve `OTEL_DB_USER` ile değiştirebilirsiniz. Bu adımda PostgreSQL kullanıcı parolanızı girin.

**macOS / Linux**

```bash
printf 'PostgreSQL parolası: '
read -rs OTEL_DB_PASSWORD
printf '\n'
export OTEL_DB_PASSWORD

cd otel-sistemi/otel-sistemi
./mvnw spring-boot:run
```

**Windows PowerShell**

```powershell
$env:OTEL_DB_PASSWORD = [System.Net.NetworkCredential]::new('', (Read-Host 'PostgreSQL parolası' -AsSecureString)).Password

Set-Location .\otel-sistemi\otel-sistemi
.\mvnw.cmd spring-boot:run
```

Uygulama adresi [http://localhost:8080](http://localhost:8080). Resepsiyon hesabı yönetici panelindeki **Personel** bölümünden, misafir hesabı ana sayfadaki kayıt ekranından açılır.

## Postman

1. **Import** ile [API koleksiyonunu](docs/postman/Otel_Yonetimi.postman_collection.json) ve [yerel ortam dosyasını](docs/postman/Otel_Yerel.postman_environment.json) içe aktarın.
2. **Otel Yerel** ortamını seçip `yoneticiEposta`, `yoneticiSifre`, `resepsiyonEposta` ve `resepsiyonSifre` alanlarını doldurun. Uygulama farklı bir portta çalışıyorsa `baseUrl` değerini güncelleyin.
3. Giriş ve sorgu testleri için önce **01 · Giriş ve yetki**, ardından **02 · Salt okunur kontroller** klasörünü çalıştırın.

> Koleksiyonun tamamı rezervasyon, konaklama ve ödeme kaydı oluşturur. Tam testi ayrı bir demo veritabanında çalıştırın.

## Proje Dosyaları

- [Proje raporu (PDF)](docs/Otel_Proje_Raporu.pdf) · 3NF açıklaması ve indeksli/indekssiz sorgu karşılaştırması
- [ER diyagramı (PDF)](docs/Otel_ER_Diyagrami.pdf) · Tablolar ve ilişkiler

## ER Diyagramı

![Otel veritabanı ER diyagramı](er_diyagrami.png)

## Liman Otel portalları

Ana menüden Misafir, Resepsiyon veya Yönetici girişini seçin. Arayüz Spring Boot tarafından sunulur. Ayrı bir ön yüz sunucusu gerekmez.

- Misafir oda kartlarında temel fiyatı görür. Gerçek ücret, konaklamanın tarihleri ve sezon kurallarıyla hesaplanır.
- Resepsiyon, ek kişiyi önce Yeni rezervasyon bölümünde misafir olarak kaydedebilir. Rezervasyon misafirleri bölümünde ana misafir dahil toplam kişi sınırı uygulanır. Oda geçmişinde ayrı bir oda kaydı bulunmayan konaklamalar “Rezervasyon” olarak işaretlenir.
- Yönetici aylık raporda “Ayın ödemelerini incele” ile aynı aya geçer. Örnek veriyle Ocak 2027 için 200 ödeme ve 800.000 TL beklenir. 101 numaralı oda ve nakit seçimi 10 ödeme ve 30.000 TL verir.
- Yönetici geçmişe oda ve temizlik kaydı ekleyebilir. Odayı hazır duruma geçirmek için resepsiyondaki Oda durumları işlemini kullanın. Geçmişe oda kaydı eklemek doluluk raporunu etkileyebilir.
- Satış ekranı rezervasyondaki oda numarasını gösterir. Oda değişikliklerinin tarihleri Oda geçmişi bölümünden incelenir.

### Fotoğraflar

Google Görseller üzerinden seçilen temsili Pexels fotoğrafları proje içinde yerel olarak sunulur. [Standart](https://www.pexels.com/photo/modern-minimalist-hotel-room-interior-design-31728406/), [Deluxe](https://www.pexels.com/photo/elegant-hotel-room-with-modern-decor-in-dubai-34631242/) ve [Suit](https://www.pexels.com/photo/modern-luxury-hotel-room-in-london-30898458/) eşlemesi portal.js içindedir. Yeni oda tipleri görsel atanıncaya kadar metinle gösterilir.
