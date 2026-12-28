const el = id => document.getElementById(id);
const para = new Intl.NumberFormat('tr-TR', {style: 'currency', currency: 'TRY'});
const sayi = new Intl.NumberFormat('tr-TR');
const tarih = new Intl.DateTimeFormat('tr-TR', {year: 'numeric', month: '2-digit', day: '2-digit'});
const ay = new Date();
el('raporForm').elements.donem.value = ay.getFullYear() + '-' + String(ay.getMonth() + 1).padStart(2, '0');
const tipAlani = {ad: 'odatipi', etiket: 'Oda tipi', secenek: 'tip', iliski: 'tipid'};
const durumlar = [['Bos', 'Boş'], ['Dolu', 'Dolu'], ['Temizlikte', 'Temizlikte'], ['Bakimda', 'Bakımda']];
const tanimlar = {
    oda: {
        yol: '/api/odalar', id: 'odaid', baslik: 'Odalar',
        alanlar: [
            {ad: 'odanumarasi', etiket: 'Oda numarası', tur: 'number', min: 1},
            {ad: 'kat', etiket: 'Kat', tur: 'number'},
            tipAlani,
            {ad: 'durum', etiket: 'Durum', secenek: durumlar}
        ]
    },
    tip: {
        yol: '/api/oda-tipleri', id: 'tipid', baslik: 'Oda tipleri',
        ozet: r => `${r.tipadi} · ${r.kapasite} kişi · ${para.format(r.temelfiyat)}`,
        alanlar: [
            {ad: 'tipadi', etiket: 'Tip adı', max: 100},
            {ad: 'kapasite', etiket: 'Kapasite', tur: 'number', min: 1},
            {ad: 'temelfiyat', etiket: 'Temel fiyat (TL)', tur: 'number', min: 0, step: '0.01'},
            {ad: 'odaaciklama', etiket: 'Açıklama', istegeBagli: true}
        ]
    },
    sezon: {
        yol: '/api/sezon-fiyatlari', id: 'sezonfiyatiid', baslik: 'Sezon fiyatları',
        ozet: r => `${r.odatipi?.tipadi ?? ''} · ${gun(r.baslangictarihi)} – ${gun(r.bitistarihi)} · ${para.format(r.gecelikfiyat)} / gece`,
        alanlar: [
            tipAlani,
            {ad: 'baslangictarihi', etiket: 'Başlangıç tarihi', tur: 'date'},
            {ad: 'bitistarihi', etiket: 'Bitiş tarihi', tur: 'date'},
            {ad: 'gecelikfiyat', etiket: 'Gecelik fiyat (TL)', tur: 'number', min: 0, step: '0.01'}
        ]
    },
    hizmet: {
        yol: '/api/hizmetler', id: 'hizmetid', baslik: 'Ek hizmetler',
        ozet: r => `${r.ad} · ${para.format(r.birimfiyat)}`,
        alanlar: [
            {ad: 'ad', etiket: 'Hizmet adı', max: 100},
            {ad: 'birimfiyat', etiket: 'Birim fiyat (TL)', tur: 'number', min: 0, step: '0.01'},
            {ad: 'aciklama', etiket: 'Açıklama', istegeBagli: true}
        ]
    },
    personel: {
        yol: '/api/personeller', id: 'personelid', baslik: 'Personel',
        ozet: r => `${r.ad} ${r.soyad} · ${r.gorev} · ${gun(r.isegiristarihi)}`,
        alanlar: [
            {ad: 'ad', etiket: 'Ad', max: 100},
            {ad: 'soyad', etiket: 'Soyad', max: 100},
            {ad: 'gorev', etiket: 'Görev', max: 100},
            {ad: 'isegiristarihi', etiket: 'İşe giriş tarihi', tur: 'date'},
            {ad: 'kullanici', etiket: 'Kullanıcı hesabı', secenek: 'hesap', iliski: 'kullaniciid'}
        ]
    }
};
const yeniHesapAlanlari = [
    {ad: 'eposta', etiket: 'Yeni hesabın e-postası', tur: 'email', max: 255},
    {ad: 'sifre', etiket: 'Geçici şifre', tur: 'password', enAz: 8},
    {ad: 'rol', etiket: 'Hesap rolü', secenek: [['Resepsiyon', 'Resepsiyon'], ['Personel', 'Personel'],
        ['Temizlik', 'Temizlik'], ['Muhasebe', 'Muhasebe']]}
];

let token;
let etkinBolum = 'rapor';
let duzenlenenId;
let baglantilar;
let islemSuruyor = false;

function gun(deger) {
    return tarih.format(new Date(deger + 'T12:00:00'));
}
function mesaj(metin) {
    el('mesaj').textContent = el('panel').hidden ? '' : metin;
    el('girisMesaj').textContent = el('panel').hidden ? metin : '';
}
async function istek(yol, {metot = 'GET', veri} = {}) {
    const headers = token ? {Authorization: 'Bearer ' + token} : {};
    if (veri !== undefined) headers['Content-Type'] = 'application/json';
    const yanit = await fetch(yol, {method: metot, headers,
        body: veri === undefined ? undefined : JSON.stringify(veri)});
    const sonuc = await yanit.json().catch(() => null);
    if (!yanit.ok) {
        if (yanit.status === 401 && token) cikis();
        const hata = new Error(sonuc?.mesaj ?? `İşlem başarısız (${yanit.status}).`);
        hata.status = yanit.status;
        throw hata;
    }
    return sonuc;
}
function cikis() {
    token = undefined;
    duzenlenenId = undefined;
    baglantilar = undefined;
    el('panel').hidden = true;
    el('girisBolumu').hidden = false;
    el('raporSonuc').hidden = true;
    el('odaArama').value = '';
    el('dokumListe').replaceChildren();
    el('ayrinti').close();
    el('ayrinti').querySelector('p').textContent='';
    el('filtre').oninput=el('filtre').onreset=el('aranan').oninput=null;
    el('odaTablosu').querySelectorAll('tbody').forEach(grup => grup.remove());
    for (const id of ['kayitlar', 'logListesi', 'alanlar', 'doluGece', 'toplamGece', 'doluluk', 'gelir']) {
        el(id).replaceChildren();
    }
}
async function calistir(dugme, islem) {
    if (islemSuruyor) return;
    islemSuruyor = true;
    el('bolumler').querySelectorAll('button').forEach(button => { button.disabled = true; });
    el('cikis').disabled = true;
    if (dugme) dugme.disabled = true;
    mesaj('');
    try {
        await islem();
    } catch (hata) {
        mesaj(hata.message);
    } finally {
        islemSuruyor = false;
        el('bolumler').querySelectorAll('button').forEach(button => { button.disabled = false; });
        el('cikis').disabled = false;
        if (dugme) dugme.disabled = false;
    }
}
function form(id, islem) {
    el(id).addEventListener('submit', event => {
        event.preventDefault();
        const alanlar = Object.fromEntries(new FormData(event.currentTarget));
        calistir(event.submitter, () => islem(alanlar));
    });
}
function dugme(metin, eylem) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = metin;
    button.className = 'metin-dugme';
    button.addEventListener('click', () => calistir(button, eylem));
    return button;
}

async function bolumAc(bolum = etkinBolum) {
    if (etkinBolum !== bolum) el('odaArama').value = '';
    etkinBolum = bolum;
    duzenlenenId = undefined;
    baglantilar = undefined;
    el('bolumler').querySelectorAll('button').forEach(button => {
        if (button.dataset.bolum === bolum) button.setAttribute('aria-current', 'page');
        else button.removeAttribute('aria-current');
    });
    el('kayitForm').hidden = true;
    el('kayitlar').replaceChildren();
    el('odaTablosu').querySelectorAll('tbody').forEach(grup => grup.remove());
    el('odaListeMesaj').hidden = true;
    el('rapor').hidden = bolum !== 'rapor';
    el('dokum').hidden = !['satis','temizlik','hesaplar','odaKayit'].includes(bolum);
    el('yonetim').hidden = !el('dokum').hidden || ['rapor', 'log'].includes(bolum);
    el('log').hidden = bolum !== 'log';
    el('odaAramaAlani').hidden = bolum !== 'oda';
    el('odaTablosuAlani').hidden = bolum !== 'oda';
    el('kayitlar').hidden = bolum === 'oda';
    if (!el('dokum').hidden) return dokumGetir(bolum === 'satis');
    if (bolum === 'rapor') return;
    if (bolum === 'log') {
        await loglariGoster();
        return;
    }

    const t = tanimlar[bolum];
    el('listeBaslik').textContent = t.baslik;
    el('yeni').hidden = true;
    const bagliYol = ['oda', 'sezon'].includes(bolum) ? '/api/oda-tipleri'
        : bolum === 'personel' ? '/api/kullanicilar' : null;
    const [kayitlar, iliskiler] = await Promise.all([istek(t.yol), bagliYol ? istek(bagliYol) : []]);
    if (!token) return;
    baglantilar = {kayitlar, iliskiler};
    if (bolum === 'oda') {
        odalariGoster();
    } else {
        for (const kayit of kayitlar) {
            const li = document.createElement('li');
            const ozet = document.createElement('span');
            ozet.textContent = t.ozet(kayit);
            if (bolum === 'personel' && kayit.kullanici?.aktif === false) {
                ozet.append(' · Erişim kapalı');
            }
            const islemler = document.createElement('div');
            islemler.className = 'satir-islemleri';
            islemler.append(dugme('Düzenle', () => formAc(kayit)));
            if (bolum === 'personel' && kayit.kullanici?.aktif) {
                islemler.append(dugme('Erişimi kapat', () => personelErisiminiKapat(kayit)));
            }
            islemler.append(dugme('Sil', () => kayitSil(kayit)));
            li.append(ozet, islemler);
            el('kayitlar').append(li);
        }
        if (!kayitlar.length) {
            const li = document.createElement('li');
            li.textContent = 'Henüz kayıt yok.';
            el('kayitlar').append(li);
        }
    }
    el('yeni').hidden = false;
}

async function loglariGoster() {
    const liste = el('logListesi');
    liste.replaceChildren();
    const kayitlar = await istek('/api/islem-loglari');
    const islemAdlari = {INSERT: 'Ekleme', UPDATE: 'Güncelleme', DELETE: 'Silme'};
    for (const log of kayitlar.sort((a, b) => b.logid - a.logid).slice(0, 100)) {
        const li = document.createElement('li');
        const detay = document.createElement('details');
        const ozet = document.createElement('summary');
        const aciklama = document.createElement('pre');
        ozet.textContent = `${log.islemtarihi.replace('T', ' ').slice(0, 16)} · ${log.tabloadi} · ${islemAdlari[log.islemturu] ?? log.islemturu}`;
        aciklama.textContent = log.aciklama;
        detay.append(ozet, aciklama);
        li.append(detay);
        liste.append(li);
    }
    if (!kayitlar.length) {
        const li = document.createElement('li');
        li.textContent = 'İşlem kaydı yok.';
        liste.append(li);
    }
}

async function personelErisiminiKapat(kayit) {
    if (!window.confirm(`${kayit.ad} ${kayit.soyad} için giriş ve panel erişimi kapatılsın mı?`)) return;
    await istek(`/api/personeller/${kayit.personelid}/devre-disi`, {metot: 'POST'});
    await bolumAc();
    mesaj('Personel hesabının erişimi kapatıldı.');
}

async function kayitSil(kayit) {
    const soru = etkinBolum === 'personel'
        ? 'Personel kaydı silinsin ve bağlı hesabın erişimi kapatılsın mı?'
        : 'Bu kayıt silinsin mi?';
    if (!window.confirm(soru)) return;
    const t = tanimlar[etkinBolum];
    try {
        await istek(`${t.yol}/${kayit[t.id]}`, {metot: 'DELETE'});
    } catch (hata) {
        if (hata.status === 409 && hata.message.includes('Kendi yönetici')) throw hata;
        if (hata.status === 409) throw new Error(etkinBolum === 'personel'
            ? 'Bu personelin geçmiş kayıtları var. Erişimi kapat seçeneğini kullanabilirsin.'
            : 'Bu kayıt başka bir işlemde kullanıldığı için silinemedi.');
        throw hata;
    }
    await bolumAc();
    mesaj('Kayıt silindi.');
}

function odalariGoster() {
    const tablo = el('odaTablosu');
    tablo.querySelectorAll('tbody').forEach(grup => grup.remove());
    if (!baglantilar) return;
    const arama = el('odaArama').value.trim().toLocaleLowerCase('tr');
    const odalar = baglantilar.kayitlar.filter(oda =>
        [oda.odanumarasi, oda.odatipi?.tipadi, durumAdi(oda.durum), `${oda.kat}. kat`]
            .some(deger => String(deger ?? '').toLocaleLowerCase('tr').includes(arama)))
        .sort((a, b) => a.kat - b.kat || a.odanumarasi - b.odanumarasi);
    el('odaListeMesaj').hidden = odalar.length > 0;
    el('odaListeMesaj').textContent = arama ? 'Aramaya uyan oda yok.' : 'Henüz oda kaydı yok.';
    let grup;
    let kat;
    for (const oda of odalar) {
        if (kat !== oda.kat) {
            kat = oda.kat;
            grup = tablo.createTBody();
            const baslikSatiri = grup.insertRow();
            baslikSatiri.className = 'kat-basligi';
            const baslik = document.createElement('th');
            baslik.scope = 'rowgroup';
            baslik.colSpan = 4;
            baslik.textContent = `${kat}. kat`;
            baslikSatiri.append(baslik);
        }
        const satir = grup.insertRow();
        satir.dataset.oda = oda.odanumarasi;
        const numara = document.createElement('th');
        numara.scope = 'row';
        numara.className = 'oda-no';
        numara.textContent = oda.odanumarasi;
        satir.append(numara);
        satir.insertCell().textContent = oda.odatipi?.tipadi ?? '';
        const durum = document.createElement('span');
        durum.className = 'durum';
        durum.dataset.durum = oda.durum;
        durum.textContent = durumAdi(oda.durum);
        satir.insertCell().append(durum);

        const islemler = document.createElement('div');
        islemler.className = 'satir-islemleri';
        const duzenle = dugme('Düzenle', () => formAc(oda));
        duzenle.setAttribute('aria-label', `${oda.odanumarasi} numaralı odayı düzenle`);
        const menu = document.createElement('details');
        menu.className = 'islem-menusu';
        const ozet = document.createElement('summary');
        ozet.textContent = '⋯';
        ozet.setAttribute('aria-label', `${oda.odanumarasi} numaralı odanın diğer işlemleri`);
        const sil = dugme('Sil', () => kayitSil(oda));
        sil.classList.add('sil-dugmesi');
        sil.setAttribute('aria-label', `${oda.odanumarasi} numaralı odayı sil`);
        menu.append(ozet, sil);
        islemler.append(duzenle, menu);
        satir.insertCell().append(islemler);
    }
}

function durumAdi(durum) {
    return durumlar.find(([deger]) => deger === durum)?.[1] ?? durum;
}

function hesapSecenekleri(kayit) {
    const kullanilanlar = new Set(baglantilar.kayitlar.map(p => p.kullanici?.kullaniciid));
    const mevcut = kayit?.kullanici?.kullaniciid;
    return baglantilar.iliskiler
        .filter(k => k.kullaniciid === mevcut || (k.aktif && k.rol !== 'Misafir' && !kullanilanlar.has(k.kullaniciid)))
        .map(k => [String(k.kullaniciid), `${k.eposta} · ${k.rol}`]);
}
function formAc(kayit) {
    const t = tanimlar[etkinBolum];
    duzenlenenId = kayit?.[t.id];
    el('formBaslik').textContent = duzenlenenId ? 'Kaydı düzenle' : 'Yeni kayıt';
    const alanlar = el('alanlar');
    alanlar.replaceChildren();
    for (const alan of t.alanlar) {
        const secenekler = alan.secenek === 'tip' ? baglantilar.iliskiler.map(tip => [tip.tipid, tip.tipadi])
            : alan.secenek === 'hesap' ? hesapSecenekleri(kayit) : alan.secenek;
        const secenek = alan.secenek === 'hesap' && !duzenlenenId
            ? [['yeni', 'Yeni personel hesabı oluştur'], ...secenekler] : secenekler;
        const mevcut = alan.iliski ? kayit?.[alan.ad]?.[alan.iliski] : kayit?.[alan.ad];
        alanEkle(alanlar, alan, mevcut, secenek);
    }
    if (etkinBolum === 'personel' && !duzenlenenId) {
        const yeniHesap = document.createElement('div');
        const hesap = el('kayitForm').elements.kullanici;
        for (const alan of yeniHesapAlanlari) alanEkle(yeniHesap, alan, null, alan.secenek);
        alanlar.append(yeniHesap);
        const goster = () => {
            yeniHesap.hidden = hesap.value !== 'yeni';
            for (const girdi of yeniHesap.querySelectorAll('input, select')) girdi.disabled = yeniHesap.hidden;
        };
        hesap.addEventListener('change', goster);
        goster();
    }
    el('kayitForm').hidden = false;
    alanlar.querySelector('input, select')?.focus();
}
function alanEkle(kapsayici, alan, mevcut, secenekler) {
    const label = document.createElement('label');
    label.textContent = alan.etiket;
    const girdi = document.createElement(secenekler ? 'select' : 'input');
    girdi.name = alan.ad;
    girdi.required = !alan.istegeBagli;
    if (secenekler) {
        girdi.append(new Option('Seç', ''), ...secenekler.map(([deger, metin]) => new Option(metin, deger)));
    } else {
        girdi.type = alan.tur ?? 'text';
        if (alan.min !== undefined) girdi.min = alan.min;
        if (alan.max !== undefined) girdi.maxLength = alan.max;
        if (alan.enAz !== undefined) girdi.minLength = alan.enAz;
        if (alan.step) girdi.step = alan.step;
        if (girdi.type === 'password') girdi.autocomplete = 'new-password';
    }
    if (mevcut !== undefined && mevcut !== null) girdi.value = mevcut;
    label.append(girdi);
    kapsayici.append(label);
}

form('giris', async veri => {
    const sonuc = await istek('/api/auth/giris', {metot: 'POST', veri});
    if (sonuc.rol !== 'Yonetici') throw new Error('Bu ekrana yönetici hesabıyla giriş yapılır.');
    token = sonuc.token;
    el('giris').reset();
    await bolumAc('rapor');
    el('girisBolumu').hidden = true;
    el('panel').hidden = false;
    await raporGetir(el('raporForm').elements.donem.value);
});

async function raporGetir(donem) {
    el('raporSonuc').hidden = true;
    const [yil, ay] = donem.split('-');
    const liste = await istek('/api/islemler/aylik-rapor?' + new URLSearchParams({yil, ay}));
    const sonuc = liste[0];
    if (!sonuc) throw new Error('Seçilen ay için rapor bulunamadı.');
    el('doluGece').textContent = sayi.format(sonuc.doluOdaGecesi);
    el('toplamGece').textContent = sayi.format(sonuc.toplamOdaGecesi);
    el('doluluk').textContent = new Intl.NumberFormat('tr-TR', {style: 'percent',
        maximumFractionDigits: 2}).format(sonuc.dolulukYuzdesi / 100);
    el('gelir').textContent = para.format(sonuc.ayliktoplamgelir);
    el('dolulukCubugu').value = sonuc.dolulukYuzdesi;
    el('raporSonuc').dataset.ay = donem;
    el('raporSonuc').hidden = false;
}

form('raporForm', ({donem}) => raporGetir(donem));
form('kayitForm', async degerler => {
    const t = tanimlar[etkinBolum];
    const yeniHesap = etkinBolum === 'personel' && degerler.kullanici === 'yeni';
    const veri = {};
    for (const alan of t.alanlar) {
        const v = degerler[alan.ad].trim();
        if (yeniHesap && alan.ad === 'kullanici') continue;
        veri[alan.ad] = alan.iliski ? {[alan.iliski]: Number(v)} : alan.tur === 'number' ? Number(v) : v;
    }
    if (yeniHesap) {
        veri.eposta = degerler.eposta;
        veri.sifre = degerler.sifre;
        veri.rol = degerler.rol;
    }
    const adres = yeniHesap ? t.yol + '/hesapla' : duzenlenenId ? `${t.yol}/${duzenlenenId}` : t.yol;
    await istek(adres, {metot: duzenlenenId ? 'PUT' : 'POST', veri});
    await bolumAc();
    mesaj('Kayıt kaydedildi.');
});

el('bolumler').addEventListener('click', event => {
    const button = event.target.closest('button[data-bolum]');
    if (button) calistir(null, () => bolumAc(button.dataset.bolum));
});
el('odaArama').addEventListener('input', odalariGoster);
el('yeni').addEventListener('click', () => calistir(null, () => formAc()));
el('vazgec').addEventListener('click', () => { el('kayitForm').hidden = true; });
el('cikis').addEventListener('click', () => { cikis(); mesaj('Oturum kapatıldı.'); });

const turMetni = {Online:'Online (demo)', Iade:'Online iade', Nakit:'Nakit', KrediKarti:'Kredi kartı', Havale:'Havale',
    Tamamlandi:'Tamamlandı', DevamEdiyor:'Devam ediyor', Bekliyor:'Bekliyor'};

el('aySatis').onclick=()=>calistir(el('aySatis'),async ()=>{
    const donem=el('raporSonuc').dataset.ay;
    await bolumAc('satis');
    const [yil,ay]=donem.split('-').map(Number);
    const f=el('filtre');
    f.elements.ilk.value=donem+'-01';
    f.elements.son.value=yerelGun(new Date(yil,ay,0));
    f.oninput();
});

function odemeGoster(r) {
    const d=el('ayrinti');
    d.querySelector('p').innerText=[
        'Ödeme #'+r.id+' · '+zaman(r.tarih),
        r.ad+' · Oda '+r.oda,
        'Rezervasyon #'+r.rezervasyonid+(r.konaklamaid ? ' · Konaklama #'+r.konaklamaid : ''),
        'Giriş '+zaman(r.giris)+' · Çıkış '+zaman(r.cikis),
        'Ek hizmetler · '+(r.hizmet||'Yok'),
        turMetni[r.yontem]+' · '+para.format(r.tutar)
    ].join('\n');
    d.showModal();
}

async function dokumGetir(satis) {
    const f=el('filtre');
    const listeModu=['hesaplar','odaKayit'].includes(etkinBolum);
    el('ekKayit').hidden=true;
    el('ekKayit').open=false;
    el('kayitAra').hidden=!listeModu;
    el('aranan').value='';
    el('aranan').oninput=null;
    f.hidden=listeModu;
    f.onreset=f.oninput=null;
    f.onsubmit=e=>e.preventDefault();
    f.reset();
    const {ilk,son,oda,tur}=f.elements;
    oda.replaceChildren();
    tur.replaceChildren();
    el('dokumBaslik').textContent=satis?'Satışlar ve ödemeler':'Temizlik geçmişi';
    el('turAdi').textContent=satis?'Ödeme yöntemi':'Durum';
    el('adet').textContent=el('tutar').textContent='';
    el('dokumListe').textContent='Yükleniyor…';
    let liste;
    try {
        if (listeModu) return await digerKayitlar(etkinBolum);
        if (satis) liste=await istek('/api/satislar');
        else {
            const [kayitlar,odalar,personel]=await Promise.all(
                ['/api/temizlik-kayitlari','/api/odalar','/api/personeller'].map(y=>istek(y)));
            ekFormHazirla(odalar,personel);
            const odaNo=new Map(odalar.map(o=>[o.odaid,o.odanumarasi]));
            const ad=new Map(personel.map(p=>[p.personelid,p.ad+' '+p.soyad]));
            liste=kayitlar.map(k=>({id:k.temizlikkaydiid,oda:odaNo.get(k.odaid),ad:ad.get(k.personelid),
                tarih:k.temizliktarihi,yontem:k.durum})).sort((a,b)=>b.tarih.localeCompare(a.tarih));
        }
    } catch (err) {
        el('dokumListe').replaceChildren('Kayıtlar alınamadı. ',dugme('Yeniden dene',()=>bolumAc()));
        throw err;
    }
    oda.append(new Option('Tüm odalar',''),...[...new Set(liste.map(r=>r.oda))].sort((a,b)=>a-b).map(n=>new Option(n,n)));
    tur.append(new Option('Tümü',''),...(satis?['Nakit','KrediKarti','Havale','Online','Iade']:['Tamamlandi','DevamEdiyor','Bekliyor'])
        .map(t=>new Option(turMetni[t],t)));
    function goster() {
        const secim=liste.filter(r=>(!ilk.value||r.tarih.slice(0,10)>=ilk.value)
            && (!son.value||r.tarih.slice(0,10)<=son.value)
            && (!oda.value||r.oda===+oda.value) && (!tur.value||r.yontem===tur.value));
        el('adet').textContent=ilk.value && son.value && ilk.value>son.value?'Tarih aralığını düzeltin.':secim.length+' kayıt';
        el('tutar').textContent=satis?para.format(secim.reduce((a,r)=>a+Math.round(100*r.tutar),0)/100):'';
        const kolonlar=['Tarih','Oda',satis?'Misafir':'Personel',satis?'Yöntem':'Durum'];
        if(satis) kolonlar.push('Tutar','İşlem');
        tablo(el('dokumListe'),kolonlar,secim.map(r=>{
            const row=[zaman(r.tarih),r.oda,r.ad,turMetni[r.yontem]];
            if(satis) row.push(para.format(r.tutar),dugme('Ayrıntı',()=>odemeGoster(r)));
            return row;
        }));
    }
    f.oninput=goster;
    f.onreset=()=>setTimeout(goster,0);
    goster();
}

async function digerKayitlar(bolum) {
    const hesaplar=bolum==='hesaplar';
    el('dokumBaslik').textContent=hesaplar?'Kullanıcılar':'Oda geçmişi';
    let satirlar, sutunlar;
    if (hesaplar) {
        const liste=await istek('/api/kullanicilar');
        sutunlar=['Hesap','E-posta','Rol','Durum'];
        satirlar=liste.map(k=>['#'+k.kullaniciid,k.eposta,k.rol==='Yonetici'?'Yönetici':k.rol,k.aktif?'Aktif':'Pasif']);
    } else {
        const [liste,odalar]=await Promise.all([istek('/api/resepsiyon/oda-gecmisi'),istek('/api/odalar')]);
        ekFormHazirla(odalar,null,liste);
        sutunlar=['Konaklama','Oda','Misafir','Başlangıç','Bitiş','Kaynak'];
        satirlar=liste.map(r=>['#'+r.id,r.oda,r.ad,zaman(r.giris),zaman(r.cikis),r.gecmisid?'Oda kaydı':'Rezervasyon']);
    }
    el('aranan').oninput=()=>{
        const q=el('aranan').value.trim().toLocaleLowerCase('tr');
        const sonuc=satirlar.filter(r=>r.join(' ').toLocaleLowerCase('tr').includes(q));
        el('adet').textContent=sonuc.length+' kayıt';
        tablo(el('dokumListe'),sutunlar,sonuc);
    };
    el('aranan').oninput();
}

function ekFormHazirla(odalar,personel,gecmis) {
    el('ekKayit').hidden=false;
    const f=el('ekForm');
    f.reset();
    for(const id of ['odaAlan','temizlikAlan']) {
        const alan=el(id);
        alan.hidden=(id==='odaAlan')===Boolean(personel);
        for(const girdi of alan.querySelectorAll('input,select')) girdi.disabled=alan.hidden;
    }
    const a=f.elements;
    a.odaid.replaceChildren(new Option('Oda seç',''),...odalar.sort((a,b)=>a.odanumarasi-b.odanumarasi)
        .map(o=>new Option(o.odanumarasi,o.odaid)));
    if(personel) {
        a.personelid.replaceChildren(new Option('Personel seç',''),...personel.map(p=>new Option(p.ad+' '+p.soyad,p.personelid)));
        a.temizliktarihi.value=yerelGun(new Date());
    } else {
        const secimler=new Map(gecmis.map(r=>[r.id,r]));
        a.konaklamaid.replaceChildren(new Option('Konaklama seç',''),...[...secimler.values()]
            .map(r=>new Option('#'+r.id+' · '+r.ad+' · '+zaman(r.baslangic),r.id)));
        a.konaklamaid.onchange=()=>{
            const k=secimler.get(+a.konaklamaid.value);
            for(const input of [a.baslangictarihi,a.bitistarihi]) {
                input.min=k?.baslangic.replace(' ','T').slice(0,19)||'';
                input.max=k?.bitis?.replace(' ','T').slice(0,19)||'';
                input.value=input===a.baslangictarihi?input.min:input.max;
            }
        };
        a.konaklamaid.onchange();
    }
}

form('ekForm',async v=>{
    const temizlik=etkinBolum==='temizlik';
    if (!temizlik && v.baslangictarihi>=v.bitistarihi) throw new Error('Bitiş başlangıçtan sonra olmalı.');
    if (!confirm('Bu geçmiş kaydı kaydedilsin mi?')) return;
    const veri=temizlik ? {...v,odaid:+v.odaid,personelid:+v.personelid}
        : {konaklama:{konaklamaid:+v.konaklamaid},oda:{odaid:+v.odaid},
            baslangictarihi:v.baslangictarihi,bitistarihi:v.bitistarihi};
    await istek(temizlik?'/api/temizlik-kayitlari':'/api/konaklama-oda-gecmisleri',{metot:'POST',veri});
    await bolumAc();
    mesaj('Geçmiş kaydı eklendi.');
});
