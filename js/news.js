
  function toast(msg, type = 'ok') {
    const t = document.getElementById('toast');
    t.textContent = msg;
    t.className = `toast show ${type}`;
    setTimeout(() => t.className = 'toast', 3500);
  }

  // ФИЛЬТР
  function filterNews(type, btn) {
    document.querySelectorAll('.ftab').forEach(b => b.classList.remove('active'));
    btn.classList.add('active');

    document.querySelectorAll('.news-card').forEach(card => {
      if (type === 'all' || card.dataset.type === type) {
        card.classList.remove('hidden');
      } else {
        card.classList.add('hidden');
      }
    });
  }

  // ПРОМОКОД
  function copyPromo(el) {
    const code = el.textContent.trim();
    navigator.clipboard.writeText(code).then(() => {
      toast(`Промокод ${code} скопирован! Вставьте при бронировании.`, 'ok');
    }).catch(() => {
      toast('Скопируйте промокод вручную: ' + code, 'ok');
    });
  }

  // ПОДПИСКА
  function subscribeNewsletter() {
    const email = document.getElementById('nl-email').value.trim();
    if (!email || !email.includes('@')) {
      toast('Введите корректный email', 'err');
      return;
    }
    toast(`✅ Вы подписались! Ждите акции на ${email}`, 'ok');
    document.getElementById('nl-email').value = '';
  }
