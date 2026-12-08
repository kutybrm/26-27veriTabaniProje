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
            `${tarihAraligi(r.giris, r.cikis)} · ${durumAdlari[r.durum] ?? r.durum}`);
        aksiyon(li, 'Ayrıntı', async () => {
            const detay = await istek(`/api/misafir/rezervasyonlar/${r.id}`);
            li.querySelector('.rezervasyon-ayrinti')?.remove();
            const bilgi = document.createElement('p');
            bilgi.className = 'rezervasyon-ayrinti ikincil-metin';
            bilgi.textContent = `Rezervasyon #${detay.id} · ${detay.kisiSayisi} kişi`;
            li.append(bilgi);
        });
        if (['Beklemede', 'Onaylandi'].includes(r.durum)) {
            aksiyon(li, 'İptal et', async () => {
                if (!window.confirm('Rezervasyon iptal edilsin mi?')) return;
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
        select.replaceChildren(...tipler.map(tip => new Option(tip.ad, tip.id)));
        await paneliYenile();
    } catch (hata) {
        cikis();
        throw hata;
    }
    bolumAc('odaBolumu');
    el('hesap').hidden = true;
    el('panel').hidden = false;
});

form('arama', async ({giris, cikis, tipId, kisiSayisi}) => {
    el('odalar').replaceChildren();
    const filtre = new URLSearchParams({giris, cikis, tipId});
    const odalar = await istek('/api/islemler/bos-odalar?' + filtre);
    if (!odalar.length) satir('odalar', 'Bu tarihlerde boş oda yok.');
    for (const oda of odalar) {
        const li = satir('odalar', `Oda ${oda.odanumarasi}`, `${oda.tipadi} · ${oda.kat}. kat`);
        aksiyon(li, 'Rezerve et', async () => {
            await istek('/api/misafir/rezervasyonlar',
                {odaNumarasi: oda.odanumarasi, giris, cikis, kisiSayisi: Number(kisiSayisi)});
            await paneliYenile();
            el('odalar').replaceChildren();
            bolumAc('rezervasyonBolumu');
            mesaj('Rezervasyon oluşturuldu.');
        });
    }
});

el('misafirBolumler').addEventListener('click', event => {
    const button = event.target.closest('button[data-bolum]');
    if (button) bolumAc(button.dataset.bolum);
});
el('cikis').addEventListener('click', () => { cikis(); mesaj('Oturum kapatıldı.'); });
