const el = id => document.getElementById(id);
const para = new Intl.NumberFormat('tr-TR', {style: 'currency', currency: 'TRY'});
let token;
let hesap;
let sonListe = 'gunluk';
let bugun;
const mesaj = metin => {
    el('mesaj').textContent = el('panel').hidden ? '' : metin;
    el('girisMesaj').textContent = el('panel').hidden ? metin : '';
};
const tarihBicimi = new Intl.DateTimeFormat('tr-TR', {dateStyle: 'long'});
const durumAdlari = {
    Beklemede: 'Beklemede', Onaylandi: 'Onaylandı', Tamamlandi: 'Tamamlandı',
    Aktif: 'Konaklıyor', CikisYapildi: 'Çıkış yapıldı'
};

async function istek(url, body) {
    const headers = token ? {Authorization: 'Bearer ' + token} : {};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    const response = await fetch(url, {
        method: body === undefined ? 'GET' : 'POST',
        headers,
        body: body === undefined ? undefined : JSON.stringify(body)
    });
    const sonuc = await response.json().catch(() => null);
    if (!response.ok) {
        if (response.status === 401 && token) cikis();
        throw new Error(sonuc?.mesaj ?? 'İşlem başarısız (' + response.status + ').');
    }
    return sonuc;
}

function bolumAc(bolum) {
    if (bolum !== 'hesapPaneli') sonListe = bolum;
    for (const button of el('resepsiyonBolumler').querySelectorAll('button[data-bolum]')) {
        const secili = button.dataset.bolum === bolum;
        el(button.dataset.bolum).hidden = !secili;
        if (secili) button.setAttribute('aria-current', 'page');
        else button.removeAttribute('aria-current');
    }
}

function cikis() {
    token = undefined;
    el('panel').hidden = true;
    el('girisBolumu').hidden = false;
    hesabiKapat();
    for (const id of ['gecmisAra','konukAra']) {
        el(id).oninput=null;
        el(id).value='';
    }
    bolumAc('gunluk');
    for (const id of ['girisler', 'cikislar', 'aktif', 'ekHizmetler', 'odemeler', 'odaDurumListesi', 'gecmisListe', 'konukListe']) {
        el(id).replaceChildren();
    }
}

async function calistir(dugme, islem) {
    if (dugme) dugme.disabled = true;
    mesaj('');
    try {
        await islem();
    } catch (hata) {
        mesaj(hata.message);
    } finally {
        if (dugme) dugme.disabled = false;
    }
}

function satir(liste, metin, ayrinti) {
    const li = document.createElement('li');
    if (ayrinti) {
        const bilgi = document.createElement('div');
        bilgi.className = 'satir-bilgi';
        const baslik = document.createElement('span');
        baslik.className = 'satir-baslik';
        baslik.textContent = metin;
        const alt = document.createElement('span');
        alt.className = 'ikincil-metin';
        alt.textContent = ayrinti;
        bilgi.append(baslik, alt);
        li.append(bilgi);
    } else {
        li.textContent = metin;
        li.className = 'liste-bos';
    }
    el(liste).append(li);
    return li;
}

function dugme(li, metin, islem) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = metin;
    button.className = 'metin-dugme satir-eylem';
    button.addEventListener('click', () => calistir(button, islem));
    li.append(button);
}

function hareketler(liste, kayitlar) {
    el(liste).replaceChildren();
    if (!kayitlar.length) satir(liste, 'Kayıt yok.');
    for (const h of kayitlar) {
        const durum = h.konaklamaDurumu ?? h.rezervasyonDurumu;
        const li = satir(liste, `Oda ${h.odaNumarasi} · ${h.misafir}`, durumAdlari[durum] ?? durum);
        if (h.konaklamaId) {
            dugme(li, 'Hesabı aç', () => hesabiAc(h.konaklamaId));
        } else if (liste === 'girisler' && h.giris <= bugun && h.cikis > bugun
                && ['Onaylandi', 'Beklemede'].includes(h.rezervasyonDurumu)) {
            if (h.odaDurumu === 'Bos') {
                dugme(li, 'Check-in', async () => {
                    const yeni = await istek(`/api/resepsiyon/rezervasyonlar/${h.rezervasyonId}/check-in`, {});
                    await yenile();
                    await hesabiAc(yeni.konaklamaId);
                    mesaj('Check-in tamamlandı.');
                });
            } else {
                const uyari = document.createElement('span');
                uyari.className = 'eksik-oda';
                uyari.textContent = 'Oda hazır değil';
                li.append(uyari);
            }
        }
    }
}

async function yenile(tarih = el('tarihForm').elements.tarih.value) {
    const sorgu = tarih ? '?' + new URLSearchParams({tarih}) : '';
    const [gunluk, aktif] = await Promise.all([
        istek('/api/resepsiyon/gunluk' + sorgu), istek('/api/resepsiyon/aktif')
    ]);
    bugun = gunluk.bugun;
    el('tarihForm').elements.tarih.value = gunluk.tarih;
    el('girislerBaslik').textContent = gunluk.tarih === bugun ? 'Bugünkü girişler' : 'Girişler';
    el('cikislarBaslik').textContent = gunluk.tarih === bugun ? 'Bugünkü çıkışlar' : 'Çıkışlar';
    el('tarih').textContent = tarihBicimi.format(new Date(gunluk.tarih + 'T12:00:00'));
    hareketler('girisler', gunluk.girisler);
    hareketler('cikislar', gunluk.cikislar);
    hareketler('aktif', aktif);
}

async function odaDurumlariniGetir() {
    const odalar = await istek('/api/islemler/oda-durumlari');
    el('odaDurumListesi').replaceChildren();
    if (!odalar.length) satir('odaDurumListesi', 'Oda kaydı yok.');
    const durumlar = {Bos: 'Boş', Dolu: 'Dolu', Temizlikte: 'Temizlikte', Bakimda: 'Bakımda'};
    for (const oda of odalar.sort((a, b) => a.odanumarasi - b.odanumarasi)) {
        const temizlik = oda.sontemizliktarihi
            ? 'Son temizlik ' + tarihBicimi.format(new Date(oda.sontemizliktarihi + 'T12:00:00'))
            : 'Temizlik kaydı yok';
        const li = satir('odaDurumListesi', `Oda ${oda.odanumarasi} · ${oda.tipadi}`,
            `${durumlar[oda.odadurumu] ?? oda.odadurumu} · ${temizlik}`);
        if (oda.odadurumu === 'Temizlikte') {
            dugme(li, 'Temizlik tamamlandı', async () => {
                await istek(`/api/resepsiyon/odalar/${oda.odanumarasi}/temizlik-tamamla`, {});
                await Promise.all([odaDurumlariniGetir(), yenile()]);
                mesaj('Oda hazır olarak işaretlendi.');
            });
        }
    }
}

async function rezervasyonSecenekleriniGetir(misafirId) {
    const [misafirler, odalar] = await Promise.all([
        istek('/api/resepsiyon/misafirler'), istek('/api/islemler/oda-durumlari')
    ]);
    const alanlar = el('rezervasyonForm').elements;
    alanlar.misafirId.replaceChildren(new Option('Misafir seç', ''), ...misafirler.map(
        m => new Option(`${m.adSoyad} (#${m.id})`, m.id)));
    if (misafirId) alanlar.misafirId.value = misafirId;
    alanlar.odaNumarasi.replaceChildren(new Option('Oda seç', ''), ...odalar
        .filter(o => o.odadurumu !== 'Bakimda')
        .sort((a, b) => a.odanumarasi - b.odanumarasi)
        .map(o => new Option(`${o.odanumarasi} · ${o.tipadi}`, o.odanumarasi)));
    tarihSiniri(el('rezervasyonForm'),bugun);
    alanlar.odaNumarasi.onchange=()=>{
        const src=foto(odalar.find(o=>o.odanumarasi===+alanlar.odaNumarasi.value)?.tipadi || '');
        el('onizleme').hidden=!src;
        if(src) el('onizleme').src=src;
    };
    alanlar.odaNumarasi.onchange();
    if (!alanlar.giris.value) alanlar.giris.value = bugun;
}

async function hesabiAc(id) {
    const [yeni, hizmetler] = await Promise.all([
        istek(`/api/resepsiyon/konaklamalar/${id}/hesap`), istek('/api/resepsiyon/hizmetler')
    ]);
    el('hizmetForm').elements.hizmetId.replaceChildren(
        ...hizmetler.map(h => new Option(`${h.ad} · ${para.format(h.birimFiyat)}`, h.id))
    );
    hesabiGoster(yeni);
    el('hesapBaslik').focus();
}

function hesabiKapat() {
    hesap = undefined;
    el('hesapPaneli').hidden = true;
    el('hesapBaglantisi').hidden = true;
}

function hesabiGoster(yeni) {
    hesap = yeni;
    el('hesapBaglantisi').hidden = false;
    bolumAc('hesapPaneli');
    el('hesapBaslik').textContent = 'Konaklama hesabı #' + hesap.konaklamaId;
    const baslik = hesap.durum === 'Aktif' ? 'Bugün çıkış tutarı ' : 'Tahsil edilen tutar ';
    el('toplam').textContent = baslik + para.format(hesap.toplam);
    el('ekHizmetler').replaceChildren();
    el('odemeler').replaceChildren();
    for (const h of hesap.hizmetler) {
        satir('ekHizmetler', h.ad, `${h.adet} × ${para.format(h.birimFiyat)}`);
    }
    for (const o of hesap.odemeler) {
        const yontem = ({KrediKarti:'Kart', Online:'Online (demo)', Iade:'İade'})[o.yontem] ?? o.yontem;
        satir('odemeler', para.format(o.tutar), `${yontem} · ${o.tarih.replace('T', ' ').slice(0, 16)}`);
    }
    if (!hesap.hizmetler.length) satir('ekHizmetler', 'Ek hizmet kaydı yok.');
    if (!hesap.odemeler.length) satir('odemeler', 'Ödeme kaydı yok.');
    el('hizmetForm').hidden = hesap.durum !== 'Aktif' || !el('hizmetForm').elements.hizmetId.options.length;
    const form = el('odemeForm');
    form.hidden = hesap.durum !== 'Aktif' || hesap.odemeler.some(o => !['Online','Iade'].includes(o.yontem));
    form.elements.yontem.disabled = form.querySelector('label').hidden = !hesap.kalan;
    form.querySelector('button').textContent = hesap.kalan ? 'Ödemeyi kaydet ve çıkışı tamamla'
        : hesap.iade ? 'İade et ve çıkışı tamamla' : 'Çıkışı tamamla';
    if (!form.hidden) el('toplam').textContent += hesap.iade
        ? ' · Demo iadesi ' + para.format(hesap.iade) : ' · Kalan ' + para.format(hesap.kalan);
}

function form(id, islem) {
    el(id).addEventListener('submit', event => {
        event.preventDefault();
        const alanlar = Object.fromEntries(new FormData(event.currentTarget));
        calistir(event.submitter, () => islem(alanlar));
    });
}

form('giris', async alanlar => {
    const sonuc = await istek('/api/auth/giris', alanlar);
    if (!['Resepsiyon', 'Yonetici'].includes(sonuc.rol)) {
        throw new Error('Bu ekrana resepsiyon veya yönetici hesabıyla giriş yapılır.');
    }
    token = sonuc.token;
    el('giris').reset();
    try {
        await yenile('');
    } catch (hata) {
        cikis();
        throw hata;
    }
    bolumAc('gunluk');
    el('girisBolumu').hidden = true;
    el('panel').hidden = false;
});

form('tarihForm', ({tarih}) => yenile(tarih));
form('rezervasyonForm', async ({misafirId, odaNumarasi, giris, cikis, kisiSayisi}) => {
    const sonuc = await istek('/api/resepsiyon/rezervasyonlar', {
        misafirId: Number(misafirId), odaNumarasi: Number(odaNumarasi),
        giris, cikis, kisiSayisi: Number(kisiSayisi)
    });
    await yenile(giris);
    el('rezervasyonForm').reset();
    bolumAc('gunluk');
    mesaj(`Rezervasyon #${sonuc.rezervasyonId} oluşturuldu.`);
});
form('misafirEkleForm', async veri => {
    const kayit = await istek('/api/misafirler', {...veri, dogumtarihi: veri.dogumtarihi || null});
    el('misafirEkleForm').reset();
    el('misafirEkleForm').closest('details').open = false;
    await rezervasyonSecenekleriniGetir(kayit.misafirid);
    mesaj('Misafir kaydedildi.');
});

form('hizmetForm', async ({hizmetId, adet}) => {
    const yeni = await istek(`/api/resepsiyon/konaklamalar/${hesap.konaklamaId}/hizmetler`,
        {hizmetId: Number(hizmetId), adet: Number(adet)});
    hesabiGoster(yeni);
    mesaj('Ek hizmet hesaba eklendi.');
});

form('odemeForm', async ({yontem}) => {
    const soru = hesap.kalan ? para.format(hesap.kalan) + ' tahsil edilerek çıkış yapılsın mı?'
        : hesap.iade ? para.format(hesap.iade) + ' iade edilerek çıkış yapılsın mı?'
        : 'Bakiye yok. Çıkış yapılsın mı?';
    if (!window.confirm(soru)) return;
    const yeni = await istek(`/api/resepsiyon/konaklamalar/${hesap.konaklamaId}/check-out`, {yontem});
    hesabiGoster(yeni);
    await yenile();
    mesaj('Çıkış tamamlandı.');
});

el('hesapKapat').addEventListener('click', () => {
    hesabiKapat();
    bolumAc(sonListe);
    el('resepsiyonBolumler').querySelector('[aria-current]').focus();
});
el('resepsiyonBolumler').addEventListener('click', event => {
    const button = event.target.closest('button[data-bolum]');
    if (!button) return;
    bolumAc(button.dataset.bolum);
    if (button.dataset.bolum === 'konuklar') calistir(button, konukGetir);
    if (button.dataset.bolum === 'odaGecmisi') calistir(button, gecmisGetir);
    if (button.dataset.bolum === 'odaDurumlari') calistir(button, odaDurumlariniGetir);
    if (button.dataset.bolum === 'rezervasyonEkle') calistir(button, rezervasyonSecenekleriniGetir);
});
el('buguneDon').addEventListener('click', event => calistir(event.currentTarget, () => yenile('')));
el('cikis').addEventListener('click', () => { cikis(); mesaj('Oturum kapatıldı.'); });

function ara(satirlar, id) {
    const q=el(id).value.trim().toLocaleLowerCase('tr');
    return satirlar.filter(s=>s.join(' ').toLocaleLowerCase('tr').includes(q));
}

async function konukGetir() {
    const alan=el('ekMisafir').elements;
    alan.rezervasyon.replaceChildren();
    alan.misafir.replaceChildren();
    el('konukListe').textContent='Yükleniyor…';
    el('konukAra').oninput=null;
    const [liste, kisiler]=await Promise.all([istek('/api/resepsiyon/konuklar'),istek('/api/resepsiyon/misafirler')]);
    const isimler=new Map(kisiler.map(m=>[m.id,m.adSoyad]));
    for (const r of liste) r.ek=r.ek ? r.ek.split(',').map(Number) : [];
    const uygun=liste.filter(r=>['Onaylandi','Beklemede'].includes(r.durum) && r.kisi>1+r.ek.length);
    alan.rezervasyon.append(new Option(uygun.length?'Rezervasyon seç':'Uygun rezervasyon yok',''),
        ...uygun.map(r=>new Option('#'+r.id+' · '+r.ad+' · Oda '+r.oda+' · '+zaman(r.giris),r.id)));
    alan.rezervasyon.onchange=()=>{
        const r=uygun.find(r=>r.id===+alan.rezervasyon.value);
        alan.misafir.replaceChildren(new Option('Misafir seç',''),...kisiler
            .filter(m=>r && r.misafirid!==m.id && !r.ek.includes(m.id))
            .map(m=>new Option(m.adSoyad+' (#'+m.id+')',m.id)));
    };
    alan.rezervasyon.onchange();
    const satirlar=liste.map(r=>['#'+r.id,r.oda,r.ad,r.ek.map(id=>isimler.get(id)||'#'+id).join(', ')||'—',
        (1+r.ek.length)+' / '+r.kisi,zaman(r.giris),zaman(r.cikis),durumAdlari[r.durum]||r.durum]);
    el('konukAra').oninput=()=>tablo(el('konukListe'),['Rez.','Oda','Misafir','Ek misafirler','Kişi','Giriş','Çıkış','Durum'],ara(satirlar,'konukAra'));
    el('konukAra').oninput();
}
form('ekMisafir',async ({rezervasyon,misafir})=>{
    await istek('/api/resepsiyon/konuklar',{rezervasyon:+rezervasyon,misafir:+misafir});
    el('konukAra').value='#'+rezervasyon;
    await konukGetir();
    mesaj('Misafir rezervasyona eklendi.');
});

async function gecmisGetir() {
    el('gecmisListe').textContent='Yükleniyor…';
    el('gecmisAra').oninput=null;
    const liste=await istek('/api/resepsiyon/oda-gecmisi');
    const satirlar=liste.map(r=>['#'+r.id,r.oda,r.ad,zaman(r.giris),zaman(r.cikis),r.gecmisid?'Oda kaydı':'Rezervasyon']);
    el('gecmisAra').oninput=()=>tablo(el('gecmisListe'),['Konaklama','Oda','Misafir','Başlangıç','Bitiş','Kaynak'],ara(satirlar,'gecmisAra'));
    el('gecmisAra').oninput();
}
