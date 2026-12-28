function genelArama(form) {
    const sonuc = document.getElementById('uygunOdalar');
    const dugme = form.querySelector('button');
    tarihSiniri(form);
    let sira = 0;
    form.oninput = () => {
        sira++;
        sonuc.replaceChildren();
    };
    form.onsubmit = async event => {
        event.preventDefault();
        const no = ++sira;
        const sorgu = new URLSearchParams(new FormData(form));
        dugme.disabled = true;
        sonuc.textContent = 'Odalar aranıyor…';
        try {
            const yanit = await fetch('/api/musaitlik?' + sorgu);
            if (!yanit.ok) throw new Error();
            const tipler = await yanit.json();
            if (sira !== no) return;
            sonuc.textContent = tipler.length
                ? 'Temel gecelik fiyatlar sezona göre değişebilir.'
                : 'Uygun oda bulunamadı. Tarihleri veya kişi sayısını değiştirin.';
            for (const tip of tipler) {
                const link = document.createElement('a');
                sorgu.set('tip', tip.tipid);
                link.href = '/misafir.html?' + sorgu;
                const bilgi = document.createElement('div');
                const ad = document.createElement('strong');
                const fiyat = document.createElement('span');
                ad.textContent = tip.tipadi + ' · ' + tip.adet + ' boş oda';
                fiyat.textContent = Number(tip.temelfiyat).toLocaleString('tr-TR') + ' ₺ / gece';
                bilgi.append(ad, fiyat);
                const devam = document.createElement('b');
                devam.textContent = 'Giriş yap →';
                link.append(bilgi, devam);
                sonuc.append(link);
            }
        } catch {
            if (sira === no) sonuc.textContent = 'Arama yapılamadı. Bilgileri kontrol edip tekrar deneyin.';
        } finally {
            dugme.disabled = false;
        }
    };
}

function profilKur(panel) {
    panel.insertAdjacentHTML('beforeend', `
        <button id="profilAc" aria-haspopup="dialog" aria-label="Profilim">
            <span aria-hidden="true"></span> Profilim
        </button>
        <dialog id="profil" aria-labelledby="profilBaslik">
            <button id="profilKapat" aria-label="Kapat">×</button>
            <h2 id="profilBaslik">Profilim</h2>
            <p id="profilMesaj" role="status"></p>
            <form id="profilForm" hidden>
                <label>Ad<input name="ad" maxlength="100" autocomplete="given-name" required></label>
                <label>Soyad<input name="soyad" maxlength="100" autocomplete="family-name" required></label>
                <label>Telefon<input name="telefon" type="tel" maxlength="20" autocomplete="tel" required></label>
                <label>E-posta<input name="eposta" type="email" maxlength="255" autocomplete="username" required></label>
                <label>Mevcut şifre<input name="sifre" type="password" autocomplete="current-password" required></label>
                <button class="birincil">Değişiklikleri kaydet</button>
            </form>
        </dialog>`);
    const pencere = el('profil');
    const form = el('profilForm');
    const durum = el('profilMesaj');
    let surum = 0;

    async function profilIstegi(veri) {
        const no = ++surum;
        const kayit = Boolean(veri);
        const kaydet = form.querySelector('button');
        kaydet.disabled = true;
        durum.textContent = kayit ? 'Kaydediliyor…' : 'Yükleniyor…';
        try {
            const yanit = await fetch('/api/profil', {
                method: kayit ? 'PUT' : 'GET',
                headers: {Authorization: 'Bearer ' + token, 'Content-Type':'application/json'},
                body: JSON.stringify(veri)
            });
            const hesap = await yanit.json().catch(() => null);
            if (no !== surum) return;
            if (yanit.status === 401) {
                pencere.close();
                cikis();
                mesaj('Oturum süresi doldu. Yeniden giriş yapın.');
                return;
            }
            if (!yanit.ok) {
                durum.textContent = hesap?.mesaj || 'Bilgilerinizi kontrol edip tekrar deneyin.';
                return;
            }
            for (const ad of ['ad','soyad','telefon','eposta']) {
                const alan = form.elements[ad];
                alan.disabled = hesap[ad] == null;
                alan.closest('label').hidden = alan.disabled;
                alan.value = hesap[ad] ?? '';
            }
            form.hidden = false;
            durum.textContent = kayit ? 'Bilgileriniz güncellendi.' : '';
        } catch {
            if (no === surum) durum.textContent = 'Bağlantı kurulamadı. Tekrar deneyin.';
        } finally {
            if (no === surum) {
                kaydet.disabled = false;
                form.elements.sifre.value = '';
            }
        }
    }
    el('profilAc').onclick = () => {
        form.hidden = true;
        pencere.showModal();
        profilIstegi();
    };
    el('profilKapat').onclick = () => pencere.close();
    pencere.onclose = () => {
        surum++;
        form.reset();
    };
    form.onsubmit = event => {
        event.preventDefault();
        profilIstegi(Object.fromEntries(new FormData(form)));
    };
}

if (document.getElementById('musaitlik')) genelArama(document.getElementById('musaitlik'));
else profilKur(document.getElementById('panel'));
