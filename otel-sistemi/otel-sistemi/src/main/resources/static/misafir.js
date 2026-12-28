const el = id => document.getElementById(id);
let token;
const mesaj = metin => {
    el('mesaj').textContent = el('panel').hidden ? '' : metin;
    el('girisMesaj').textContent = el('panel').hidden ? metin : '';
};
const tarihBicimi = new Intl.DateTimeFormat('tr-TR', {dateStyle: 'medium'});
const durumAdlari = {
    Beklemede: 'Beklemede', Onaylandi: 'Onaylandı', IptalEdildi: 'İptal edildi',
    Tamamlandi: 'Tamamlandı', NoShow: 'Giriş yapılmadı'
};

function tarihAraligi(giris, cikis) {
    return [giris, cikis].map(gun => tarihBicimi.format(new Date(gun.slice(0, 10) + 'T12:00:00'))).join(' – ');
}

function bolumAc(id) {
    for (const button of el('misafirBolumler').querySelectorAll('button[data-bolum]')) {
        const secili = button.dataset.bolum === id;
        el(button.dataset.bolum).hidden = !secili;
        if (secili) button.setAttribute('aria-current', 'page');
        else button.removeAttribute('aria-current');
    }
}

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
        const hata = new Error(sonuc?.mesaj ?? 'İşlem başarısız (' + response.status + ').');
        hata.status = response.status;
        throw hata;
    }
    return sonuc;
}

function cikis() {
    token = undefined;
    el('rezDetay').close();
    el('demoOdeme').close();
    el('olanaklar').replaceChildren();
    el('panel').hidden = true;
    el('hesap').hidden = false;
    el('odalar').replaceChildren();
    el('rezervasyonlar').replaceChildren();
    el('gecmis').replaceChildren();
}

async function calistir(dugme, islem) {
    if (dugme) dugme.disabled = true;
    mesaj('');
    try {
        await islem();
    } catch (hata) {
        if (hata.status === 401 && token) cikis();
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

function aksiyon(li, metin, islem) {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = metin;
    button.className = 'metin-dugme satir-eylem';
    button.addEventListener('click', () => calistir(button, islem));
    li.append(button);
}

async function paneliYenile() {
    const [rezervasyonlar, gecmis] = await Promise.all([
        istek('/api/misafir/rezervasyonlar'), istek('/api/misafir/konaklama-gecmisi')
    ]);
    el('rezervasyonlar').replaceChildren();
    el('gecmis').replaceChildren();
    if (!rezervasyonlar.length) satir('rezervasyonlar', 'Henüz rezervasyon yok.');
    if (!gecmis.length) satir('gecmis', 'Tamamlanmış konaklama yok.');
    for (const r of rezervasyonlar) {
        const li = satir('rezervasyonlar', `Oda ${r.odaNumarasi}`,
            `${tarihAraligi(r.giris, r.cikis)} · ${durumAdlari[r.durum] ?? r.durum} · ${odemeDurumu(r)}`);
        aksiyon(li, 'Ayrıntı', async () => {
            const detay = await istek(`/api/misafir/rezervasyonlar/${r.id}`);
            if (token && li.isConnected && !el('rezervasyonBolumu').hidden && !el('rezDetay').open) {
                rezervasyonGoster(detay, li.querySelector('button'));
            }
        });
        if (r.odemeSonu) aksiyon(li, 'Ödemeye dön', () => demoGoster(r));
        if (['Beklemede', 'Onaylandi'].includes(r.durum)) {
            aksiyon(li, 'İptal et', async () => {
                if (!window.confirm(r.onlineTutar ? para.format(r.onlineTutar) + ' iade edilerek rezervasyon iptal edilsin mi?' : 'Rezervasyon iptal edilsin mi?')) return;
                await istek(`/api/misafir/rezervasyonlar/${r.id}/iptal`, {});
                await paneliYenile();
                mesaj('Rezervasyon iptal edildi.');
            });
        }
    }
    for (const k of gecmis) {
        satir('gecmis', `Oda ${k.odaNumarasi}`, tarihAraligi(k.giris, k.cikis));
    }
}

function form(id, islem) {
    el(id).addEventListener('submit', event => {
        event.preventDefault();
        const alanlar = Object.fromEntries(new FormData(event.currentTarget));
        calistir(event.submitter, () => islem(alanlar));
    });
}

form('kayit', async alanlar => {
    await istek('/api/misafir/kayit', alanlar);
    el('giris').elements.eposta.value = alanlar.eposta;
    el('kayit').reset();
    el('kayit').closest('details').open = false;
    el('giris').elements.sifre.focus();
    mesaj('Hesabın oluşturuldu. Şifrenle giriş yapabilirsin.');
});

form('giris', async alanlar => {
    const sonuc = await istek('/api/auth/giris', alanlar);
    if (sonuc.rol !== 'Misafir') throw new Error('Bu ekran misafir hesabıyla çalışır.');
    token = sonuc.token;
    el('giris').reset();
    try {
        const tipler = await istek('/api/misafir/oda-tipleri');
        const select = el('arama').elements.tipId;
        tipler.sort((a,b)=>a.fiyat-b.fiyat);
        select.replaceChildren(...tipler.map(tip => new Option(tip.ad, tip.id)));
        tarihSiniri(el('arama'));
        odaSekmeleri(tipler, select);
        await paneliYenile();
    } catch (hata) {
        cikis();
        throw hata;
    }
    bolumAc('odaBolumu');
    el('hesap').hidden = true;
    el('panel').hidden = false;
    const secim = new URLSearchParams(location.search);
    const form = el('arama');
    const alan = form.elements;
    if (secim.has('tip') && [...alan.tipId.options].some(o => o.value === secim.get('tip'))) {
        alan.tipId.value = secim.get('tip');
        alan.tipId.onchange();
        alan.giris.value = secim.get('giris');
        alan.cikis.value = secim.get('cikis');
        alan.kisiSayisi.value = secim.get('kisi');
        history.replaceState(null, '', location.pathname);
        tarihSiniri(form);
        if (form.checkValidity()) form.requestSubmit(form.querySelector('button'));
    }
});

let aramaNo=0;
for (const tur of ['input','change']) el('arama').addEventListener(tur,()=>{
    aramaNo++;
    el('odalar').replaceChildren();
});
form('arama', async ({giris, cikis, tipId, kisiSayisi}) => {
    el('odalar').replaceChildren();
    const no=++aramaNo;
    const filtre = new URLSearchParams({giris, cikis, tipId});
    const odalar = await istek('/api/islemler/bos-odalar?' + filtre);
    if (no!==aramaNo || !token) return;
    if (!odalar.length) satir('odalar', 'Bu tarihlerde boş oda yok.');
    for (const oda of odalar) {
        const li = satir('odalar', `Oda ${oda.odanumarasi}`, `${oda.tipadi} · ${oda.kat}. kat`);
        aksiyon(li, 'Rezerve et', async () => {
            const veri = {odaNumarasi: oda.odanumarasi, giris, cikis, kisiSayisi: Number(kisiSayisi)};
            const ozet = await istek('/api/misafir/rezervasyon-ozeti', veri);
            if (no !== aramaNo || !li.isConnected || el('odaBolumu').hidden || document.querySelector('dialog[open]')) return;
            fiyatGoster(oda, veri, ozet, li.querySelector('button'));
        });
    }
});

el('misafirBolumler').addEventListener('click', event => {
    const button = event.target.closest('button[data-bolum]');
    if (!button) return;
    mesaj('');
    bolumAc(button.dataset.bolum);
    if (button.dataset.bolum === 'olanakBolumu') calistir(button, olanaklariGetir);
});
el('cikis').addEventListener('click', () => { cikis(); mesaj('Oturum kapatıldı.'); });

function odaAciklamasi(tip) {
    const ad = tip.ad.trim().toLocaleLowerCase('tr');
    const metin = tip.aciklama?.trim();
    if (metin && ![ad, ad + ' oda'].includes(metin.toLocaleLowerCase('tr'))) return metin;
    const tanitim = new Map([
        ['standart', 'Günü dışarıda geçirip akşam dinlenmek isteyenler için sade bir seçenek. Kısa iş seyahatleri ve hafta sonu kaçamakları için ideal.'],
        ['deluxe', 'Odada da vakit geçirmeyi sevenler için. Birlikte seyahat eden küçük gruplar ve çocuklu aileler için uygun bir seçenek.'],
        ['suit', 'Ailece veya arkadaşlarınızla aynı odada konaklamak istiyorsanız Suit’i tercih edebilirsiniz. Uzun tatillerde birlikte vakit geçirmek için rahat bir seçenek.']
    ]);
    return tanitim.get(ad) || 'Bu oda tipinde en fazla ' + tip.kapasite + ' kişi konaklayabilir.';
}

function odaSekmeleri(tipler, select) {
    const sekmeler = el('tipler');
    const paneller = el('odaTanitimlari');
    sekmeler.replaceChildren();
    paneller.replaceChildren();
    el('arama').hidden = sekmeler.hidden = !tipler.length;
    if (!tipler.length) {
        paneller.textContent = 'Henüz oda tipi tanımlanmamış.';
        return;
    }
    const fiyat = new Intl.NumberFormat('tr-TR', {maximumFractionDigits: 2});
    tipler.forEach((tip, i) => {
        const sekme = document.createElement('button');
        const panel = document.createElement('article');
        sekme.type = 'button';
        sekme.id = 'sekme-' + tip.id;
        sekme.textContent = tip.ad;
        sekme.setAttribute('role', 'tab');
        panel.id = 'tanitim-' + tip.id;
        panel.setAttribute('role', 'tabpanel');
        panel.setAttribute('aria-labelledby', sekme.id);
        panel.tabIndex = 0;
        sekme.setAttribute('aria-controls', panel.id);
        sekme.onclick = () => {
            if (select.selectedIndex === i) return;
            select.selectedIndex = i;
            select.dispatchEvent(new Event('change', {bubbles: true}));
        };
        sekme.onkeydown = event => {
            const n = tipler.length;
            const hedef = {ArrowRight: (i+1)%n, ArrowLeft: (i+n-1)%n, Home: 0, End: n-1}[event.key];
            if (!Number.isInteger(hedef)) return;
            event.preventDefault();
            sekmeler.children[hedef].focus();
            sekmeler.children[hedef].click();
        };
        const kaynak = foto(tip.ad);
        if (kaynak) {
            const resim = new Image();
            resim.src = kaynak;
            resim.alt = tip.ad + ' oda örneği';
            panel.append(resim);
        }
        const bilgi = document.createElement('div');
        const baslik = document.createElement('h2');
        baslik.textContent = tip.ad + ' oda';
        const aciklama = document.createElement('p');
        aciklama.textContent = odaAciklamasi(tip);
        const kapasite = document.createElement('span');
        kapasite.textContent = 'En fazla ' + tip.kapasite + ' kişi';
        const tutar = document.createElement('strong');
        tutar.textContent = fiyat.format(tip.fiyat) + ' ₺ / gece';
        bilgi.append(kapasite, baslik, aciklama, tutar);
        panel.append(bilgi);
        sekmeler.append(sekme);
        paneller.append(panel);
    });
    select.onchange = () => {
        const index = select.selectedIndex;
        [...sekmeler.children].forEach((sekme, i) => {
            sekme.setAttribute('aria-selected', i === index);
            sekme.tabIndex = i === index ? 0 : -1;
            paneller.children[i].hidden = i !== index;
        });
        sekmeler.children[index].scrollIntoView({block:'nearest', inline:'nearest'});
        const kisi = el('arama').elements.kisiSayisi;
        kisi.max = tipler[index].kapasite;
        if (+kisi.value > +kisi.max) kisi.value = kisi.max;
        el('odalar').replaceChildren();
    };
    select.onchange();
}

const para = new Intl.NumberFormat('tr-TR', {style:'currency', currency:'TRY', minimumFractionDigits:0, maximumFractionDigits:2});

function fiyatGoster(oda, veri, ozet, kaynak) {
    const pencere = el('fiyatOzeti');
    const onay = el('ozetOnay');
    const kapat = el('ozetKapat');
    el('ozetOda').textContent = oda.tipadi + ' · Oda ' + veri.odaNumarasi + ' · ' + veri.kisiSayisi + ' kişi';
    el('ozetTarih').textContent = tarihAraligi(veri.giris, veri.cikis) + ' · ' + ozet.gece + ' gece';
    el('fiyatSatirlari').replaceChildren(...ozet.kalemler.map(kalem => {
        const satir = document.createElement('div');
        const tutar = document.createElement('strong');
        tutar.textContent = para.format(kalem.tutar);
        satir.append(kalem.tarife + ' · ' + kalem.gece + ' gece × ' + para.format(kalem.fiyat), tutar);
        return satir;
    }));
    el('odaToplami').textContent = para.format(ozet.toplam);
    el('ozetMesaj').textContent = '';
    el('otelde').checked = true;
    const tercih = el('odemeSecimi');
    tercih.onchange = () => {
        const online = el('online').checked;
        onay.textContent = online ? 'Ödemeye geç' : 'Rezervasyonu onayla';
        el('odemeBilgi').textContent = online
            ? 'Demo ödeme için oda 30 dakika ayrılır. Ödeme başarısız olursa oda serbest kalır.'
            : 'Çıkışta konaklama ve ek hizmetleri resepsiyonda ödeyin.';
    };
    tercih.onchange();
    onay.disabled = false;
    kapat.onclick = () => pencere.close();
    pencere.oncancel = event => { if (kapat.disabled) event.preventDefault(); };
    pencere.onclose = () => kaynak.focus();
    onay.onclick = async () => {
        let kayit;
        onay.disabled = kapat.disabled = tercih.disabled = true;
        el('ozetMesaj').textContent = 'Rezervasyon kaydediliyor…';
        try {
            kayit = await istek('/api/misafir/rezervasyonlar', {...veri, beklenenToplam: ozet.toplam, online: el('online').checked});
        } catch (hata) {
            if (hata.status === 401) {
                pencere.close();
                cikis();
                mesaj('Yeniden giriş yapın.');
            } else {
                el('ozetMesaj').textContent = hata.status ? hata.message : 'Bağlantı kesildi. Rezervasyonlarınızı kontrol edin.';
            }
            return;
        } finally {
            tercih.disabled = kapat.disabled = false;
        }
        pencere.close();
        el('odalar').replaceChildren();
        bolumAc('rezervasyonBolumu');
        await calistir(null, async () => {
            await paneliYenile();
            if (kayit.odemeSonu) demoGoster(kayit);
            else mesaj('Rezervasyon oluşturuldu. Ödemeyi otelde yapabilirsiniz.');
        });
    };
    pencere.showModal();
}
const tarihSaat = new Intl.DateTimeFormat('tr-TR', {dateStyle:'medium', timeStyle:'short'});

function rezervasyonGoster(r, kaynak) {
    const pencere = el('rezDetay');
    const resim = el('detayResim');
    const yol = foto(r.odaTipi);
    resim.hidden = !yol;
    if (yol) resim.src = yol;
    el('detayNo').textContent = 'Rezervasyon #' + r.id;
    el('detayDurum').textContent = durumAdlari[r.durum] ?? r.durum;
    el('detayBaslik').textContent = r.odaTipi + ' · Oda ' + r.odaNumarasi;
    const gun = t => tarihBicimi.format(new Date(t + 'T12:00:00'));
    const gece = (Date.parse(r.cikis) - Date.parse(r.giris)) / 86400000;
    const alanlar = [
        ['Giriş', gun(r.giris)], ['Çıkış', gun(r.cikis)],
        ['Konaklama', gece + ' gece'], ['Misafir sayısı', r.kisiSayisi + ' kişi'],
        ['Rezervasyon sahibi', r.misafir], ['Kat', r.kat === 0 ? 'Zemin' : r.kat + '. kat'],
        ['Oluşturulma', tarihSaat.format(new Date(r.olusturma))],
        ['Ödeme', odemeDurumu(r)],
        ...(r.onlineTutar ? [['Online ödeme', para.format(r.onlineTutar)]] : []),
        ...(r.iade ? [['İade', para.format(r.iade)]] : []),
        ['Net ödenen', r.odenen == null ? 'Ödeme kaydı yok' : para.format(r.odenen)]
    ];
    el('detayAlanlar').replaceChildren(...alanlar.map(([ad,deger]) => {
        const grup = document.createElement('div');
        const etiket = document.createElement('dt');
        const bilgi = document.createElement('dd');
        etiket.textContent = ad;
        bilgi.textContent = deger;
        grup.append(etiket, bilgi);
        return grup;
    }));
    pencere.onclose = () => {
        el('detayAlanlar').replaceChildren();
        kaynak.focus();
    };
    pencere.showModal();
    pencere.scrollTop = 0;
}

async function olanaklariGetir() {
    const liste = el('olanaklar');
    const oturum = token;
    liste.textContent = 'Olanaklar yükleniyor…';
    let hizmetler;
    try {
        hizmetler = await istek('/api/misafir/olanaklar');
    } catch (hata) {
        liste.replaceChildren();
        const tekrar = document.createElement('button');
        tekrar.className = 'ikincil';
        tekrar.textContent = 'Yeniden dene';
        tekrar.onclick = () => calistir(tekrar, olanaklariGetir);
        liste.append(tekrar);
        throw hata;
    }
    if (oturum !== token) return;
    liste.replaceChildren();
    if (!hizmetler.length) liste.textContent = 'Şu anda listelenen hizmet yok.';
    for (const hizmet of hizmetler) {
        const kart = document.createElement('li');
        const ad = hizmet.ad.trim().toLocaleLowerCase('tr');
        const simgeler = {
            'kahvaltı':'M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5ZM17 10h2a3 3 0 0 1 0 6h-2M3 22h16M8 6V3m5 3V2',
            'otopark':'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2ZM10 17V7h3a3 3 0 0 1 0 6h-3'
        };
        const ns = 'http://www.w3.org/2000/svg';
        const simge = document.createElementNS(ns, 'svg');
        simge.setAttribute('viewBox','0 0 24 24');
        simge.setAttribute('aria-hidden','true');
        const cizgi = document.createElementNS(ns,'path');
        cizgi.setAttribute('d', Object.hasOwn(simgeler,ad) ? simgeler[ad] : 'M2 19h20M4 16a8 8 0 0 1 16 0ZM12 8V5m-2 0h4');
        simge.append(cizgi);
        const baslik = document.createElement('h2');
        baslik.textContent = hizmet.ad;
        const bilgi = document.createElement('p');
        bilgi.textContent = hizmet.aciklama?.trim() || (ad === 'kahvaltı'
            ? 'Kahvaltı saatlerini ve menüyü resepsiyondan öğrenebilirsiniz.'
            : ad === 'otopark' ? 'Aracınız için yer durumunu girişten önce sorabilirsiniz.'
            : 'Hizmet ayrıntıları için resepsiyona danışabilirsiniz.');
        const fiyat = document.createElement('strong');
        fiyat.textContent = Number(hizmet.fiyat) === 0 ? 'Ücretsiz' : para.format(hizmet.fiyat) + ' / birim';
        kart.append(simge, baslik, bilgi, fiyat);
        liste.append(kart);
    }
}

function odemeDurumu(r) {
    if (r.odemeSonu) return 'Online ödeme bekleniyor';
    if (r.iade) return r.iade === r.onlineTutar ? 'İade edildi' : 'Kısmi iade';
    if (r.onlineTutar) return 'Online ödendi';
    if (r.odenen != null) return 'Otelde ödendi';
    return ['IptalEdildi','NoShow'].includes(r.durum) ? 'Ödeme yok' : 'Otelde öde';
}

function demoGoster(r) {
    const d = el('demoOdeme');
    const onay = el('demoOnay'), red = el('demoRed'), kapat = el('demoKapat');
    el('demoOda').textContent = 'Oda ' + r.odaNumarasi + ' · ' + tarihAraligi(r.giris, r.cikis);
    el('demoTutar').textContent = para.format(r.odemeTeklifi);
    el('demoMesaj').textContent = '';
    onay.disabled = red.disabled = kapat.disabled = false;
    kapat.textContent = 'Daha sonra öde';
    function saat() {
        const sn = Math.max(0, Math.ceil((Date.parse(r.odemeSonu) - Date.now()) / 1000));
        el('demoSure').textContent = sn
            ? 'Kalan süre · ' + Math.floor(sn / 60) + ':' + String(sn % 60).padStart(2,'0')
            : 'Süre doldu. Lütfen yeniden oda arayın.';
        if (!sn) {
            onay.disabled = red.disabled = true;
            kapat.textContent = 'Kapat';
        }
    }
    saat();
    const timer = setInterval(saat, 1000);
    d.onclose = () => {
        clearInterval(timer);
        if (token && (Date.parse(r.odemeSonu) <= Date.now() || el('demoMesaj').textContent)) {
            calistir(null, paneliYenile);
        }
    };
    d.oncancel = e => { if (kapat.disabled) e.preventDefault(); };
    kapat.onclick = () => d.close();
    async function tamamla(basarili) {
        onay.disabled = red.disabled = kapat.disabled = true;
        try {
            await istek('/api/misafir/rezervasyonlar/' + r.id + '/demo-odeme', {basarili});
        } catch (hata) {
            el('demoMesaj').textContent = hata.message + ' Rezervasyonlarınızı kontrol edin.';
            kapat.disabled = false;
            kapat.textContent = 'Kapat';
            return;
        }
        d.close();
        await calistir(null, async () => {
            await paneliYenile();
            mesaj(basarili ? 'Demo ödeme alındı. Rezervasyonunuz onaylandı.'
                : 'Demo ödeme başarısız oldu. Rezervasyon iptal edildi ve oda serbest bırakıldı.');
        });
    }
    onay.onclick = () => tamamla(true);
    red.onclick = () => tamamla(false);
    d.showModal();
}
