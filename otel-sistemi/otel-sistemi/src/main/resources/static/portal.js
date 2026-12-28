const foto = ad => ({standart:'/standart.jpg', deluxe:'/deluxe.jpg', suit:'/suit.jpg'})[ad.trim().toLocaleLowerCase('tr')];
const yerelGun = d => [d.getFullYear(), d.getMonth()+1, d.getDate()].map(n=>String(n).padStart(2,'0')).join('-');
function tarihSiniri(form, bugun = yerelGun(new Date())) {
    const {giris, cikis} = form.elements;
    giris.min = bugun;
    if (giris.value < bugun) giris.value = bugun;
    function aralik() {
        const son = new Date((giris.value || bugun) + 'T12:00');
        son.setDate(son.getDate()+1);
        cikis.min = yerelGun(son);
        if (cikis.value < cikis.min) cikis.value = cikis.min;
    }
    giris.oninput = aralik;
    aralik();
}

function tablo(kutu, basliklar, satirlar) {
    kutu.replaceChildren();
    if (!satirlar.length) {
        kutu.textContent = 'Bu seçimle eşleşen kayıt yok.';
        return;
    }
    const t = document.createElement('table');
    const tr = t.createTHead().insertRow();
    for (const ad of basliklar) {
        const th = document.createElement('th');
        th.textContent = ad;
        tr.append(th);
    }
    const govde = t.createTBody();
    for (const satir of satirlar) {
        const row = govde.insertRow();
        satir.forEach((deger,i)=>{
            const td=row.insertCell();
            td.dataset.etiket=basliklar[i];
            td.append(deger ?? '—');
        });
    }
    kutu.append(t);
}
function zaman(t) {
    return t ? t.slice(0,10).split('-').reverse().join('.')+' '+t.slice(11,16) : '—';
}
document.addEventListener('keydown', e => {
    if (e.key !== 'Escape' || document.querySelector('dialog[open]')) return;
    const detay = document.activeElement.closest('details[open]');
    if (detay) {
        detay.open=false;
        detay.querySelector('summary').focus();
    } else if (document.querySelector('#kayitForm:not([hidden])')) {
        document.getElementById('vazgec').click();
        document.getElementById('yeni').focus();
    }
});
