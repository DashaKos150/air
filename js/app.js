
const API = '../php/api.php';
let selectedFlight = null;
let selectedClass  = 'economy';
let promoDiscount  = 0;
let currentBookingRef = '';


const $ = id => document.getElementById(id);

function fmt(n) {
  return Number(n).toLocaleString('ru-RU') + ' ₽';
}

function fmtDT(s) {
  const d = new Date(s);
  return d.toLocaleString('ru-RU', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' });
}

function fmtDur(min) {
  return `${Math.floor(min / 60)}ч ${min % 60}м`;
}

function toast(msg, type = 'ok') {
  const t = $('toast');
  t.textContent = msg;
  t.className = `toast show ${type}`;
  setTimeout(() => t.className = 'toast', 3500);
}

// API ВЫЗОВ
async function api(action, params = '', method = 'GET', body = null) {
  const url = `${API}?action=${action}${params ? '&' + params : ''}`;
  const opts = { method, headers: { 'Content-Type': 'application/json' } };
  if (body) opts.body = JSON.stringify(body);
  const r = await fetch(url, opts);
  return r.json();
}

// ЗАГРУЗГА ГОРОДОВ
async function loadCities() {
  const res = await api('cities');
  if (!res.ok) return;
  const opts = res.data.map(c => `<option value="${c.iata_code}">${c.name} (${c.iata_code})</option>`).join('');
  $('s-origin').innerHTML = '<option value="">— Откуда —</option>' + opts;
  $('s-dest').innerHTML   = '<option value="">— Куда —</option>' + opts;
}

// ЗАГРУЗКА КАТЕГОРИЙ
async function loadCategories() {
  const res = await api('categories');
  if (!res.ok) return;

  // ВЫБОР РЕЖИМА
  $('b-category').innerHTML = res.data.map(c => `
    <option value="${c.id}" data-disc="${c.discount_pct}">
      ${c.name}${c.discount_pct > 0 ? ' (-' + c.discount_pct + '%)' : ''}
    </option>`).join('');

  // СЕТКА СКИДОК
  $('discount-grid').innerHTML = res.data.map(c => `
    <div class="dc-card">
      <div class="dc-pct">${c.discount_pct > 0 ? '-' + c.discount_pct + '%' : 'Без скидки'}</div>
      <div class="dc-name">${c.name}</div>
      <div class="dc-desc">${c.description || ''}</div>
    </div>`).join('');
}

// ЗАГРУЗКА СТАТИСТИК
async function loadStats() {
  const res = await api('stats');
  if (!res.ok) return;
  const d = res.data;
  $('stat-flights').textContent    = d.total_flights;
  $('stat-cities').textContent     = d.total_cities;
  $('stat-bookings').textContent   = d.total_bookings;
  $('stat-passengers').textContent = d.total_passengers;
}

// ЗАГРУЗКА РАССПИСАНИЯ
async function loadSchedule() {
  const res = await api('schedule');
  const tbody = $('schedule-body');
  if (!res.ok) { tbody.innerHTML = '<tr><td colspan="9" class="empty">Ошибка загрузки</td></tr>'; return; }
  if (!res.data.length) { tbody.innerHTML = '<tr><td colspan="9" class="empty">Нет предстоящих рейсов</td></tr>'; return; }

  const statusRu = { scheduled: 'По расписанию', boarding: 'Посадка', departed: 'Вылетел', cancelled: 'Отменён', delayed: 'Задержан' };

  tbody.innerHTML = res.data.map(f => `
    <tr>
      <td><strong style="color:var(--sky)">${f.flight_number}</strong></td>
      <td>${f.origin_city} <span style="color:var(--muted)">(${f.origin_iata})</span></td>
      <td>${f.dest_city} <span style="color:var(--muted)">(${f.dest_iata})</span></td>
      <td>${fmtDT(f.departure_time)}</td>
      <td>${fmtDT(f.arrival_time)}</td>
      <td>${fmt(f.economy_price)}</td>
      <td>${fmt(f.business_price)}</td>
      <td><span class="status-badge sb-${f.status}">${statusRu[f.status] || f.status}</span></td>
      <td>
        Э: <strong style="color:#4ade80">${f.economy_available}</strong> /
        Б: <strong style="color:var(--sky)">${f.business_available}</strong>
        <br><button class="btn-book" style="margin-top:4px;font-size:.72rem;padding:5px 10px"
          onclick='openModal(${JSON.stringify(f)})'>Купить</button>
      </td>
    </tr>`).join('');
}

// ПОИСК 
async function searchFlights() {
  const origin = $('s-origin').value;
  const dest   = $('s-dest').value;
  const date   = $('s-date').value;
  const cls    = $('s-class').value;

  if (!origin || !dest) { toast('Выберите города отправления и назначения', 'err'); return; }
  if (!date) { toast('Выберите дату', 'err'); return; }
  if (origin === dest) { toast('Города не должны совпадать', 'err'); return; }

  const section = $('results-section');
  const list    = $('results-list');
  section.style.display = 'block';
  list.innerHTML = '<div class="empty"><span class="spinner"></span> Ищем рейсы…</div>';
  $('results-count').textContent = 'Поиск…';
  section.scrollIntoView({ behavior: 'smooth' });

  const res = await api('search_flights', `origin=${origin}&dest=${dest}&date=${date}&class=${cls}`);
  if (!res.ok) { list.innerHTML = `<div class="empty"><h3>Ошибка</h3><p>${res.msg}</p></div>`; return; }
  if (!res.data.length) {
    list.innerHTML = '<div class="empty"><h3>Рейсы не найдены</h3><p>Попробуйте другую дату или класс</p></div>';
    $('results-count').innerHTML = '<strong>0 рейсов</strong> по вашему запросу';
    return;
  }

  $('results-count').innerHTML = `Найдено <strong>${res.data.length}</strong> ${res.data.length === 1 ? 'рейс' : 'рейсов'} · ${origin} → ${dest}`;

  list.innerHTML = res.data.map(f => {
    const avail = cls === 'economy' ? f.economy_available : f.business_available;
    const price = cls === 'economy' ? f.economy_price : f.business_price;
    return `
    <div class="flight-card">
      <div>
        <div class="fc-code">${f.origin_iata}</div>
        <div class="fc-time">${new Date(f.departure_time).toLocaleTimeString('ru-RU', { hour: '2-digit', minute: '2-digit' })}</div>
        <div class="fc-city">${f.origin_city}</div>
      </div>
      <div class="fc-route">
        <div class="fc-plane">✈</div>
        <div class="fc-line"></div>
        <div class="fc-duration">${fmtDur(f.base_duration_min)}</div>
      </div>
      <div>
        <div class="fc-code">${f.dest_iata}</div>
        <div class="fc-time">${new Date(f.arrival_time).toLocaleTimeString('ru-RU', { hour: '2-digit', minute: '2-digit' })}</div>
        <div class="fc-city">${f.dest_city}</div>
      </div>
      <div class="fc-price-block">
        <div>
          <div class="fc-class">${f.flight_number} · ${cls === 'economy' ? 'Эконом' : 'Бизнес'}</div>
          <div class="fc-price">${fmt(price)}</div>
          <div class="fc-seats">Осталось мест: ${avail}</div>
          <button class="btn-book" onclick='openModal(${JSON.stringify(f)}, "${cls}")'>Купить</button>
        </div>
      </div>
    </div>`;
  }).join('');
}

function setClass(cls, btn) {
  document.querySelectorAll('.stab').forEach(b => b.classList.remove('active'));
  btn.classList.add('active');
  $('s-class').value = cls;
}

// РЕЖИМ
function openModal(flight, cls) {
  selectedFlight = flight;
  selectedClass  = cls || $('s-class').value || 'economy';
  promoDiscount  = 0;
  $('b-promo').value = '';

  const dep = fmtDT(flight.departure_time);
  const arr = fmtDT(flight.arrival_time);
  $('modal-flight-info').innerHTML = `
    <div>
      <div class="mfi-route">${flight.origin_iata} → ${flight.dest_iata}</div>
      <div class="mfi-detail">${flight.origin_city} — ${flight.dest_city}</div>
    </div>
    <div>
      <div class="mfi-detail">Рейс: <strong style="color:var(--sky)">${flight.flight_number}</strong></div>
      <div class="mfi-detail">${dep} → ${arr}</div>
      <div class="mfi-detail">${selectedClass === 'economy' ? 'Эконом' : 'Бизнес'} класс</div>
    </div>`;

  updatePriceSummary();
  $('booking-modal').classList.add('open');
  document.body.style.overflow = 'hidden';
}

function closeModal() {
  $('booking-modal').classList.remove('open');
  document.body.style.overflow = '';
  selectedFlight = null;
}

function updatePriceSummary() {
  if (!selectedFlight) return;
  const base    = parseFloat(selectedClass === 'economy' ? selectedFlight.economy_price : selectedFlight.business_price);
  const catSel  = $('b-category');
  const catDisc = catSel.selectedOptions[0] ? parseFloat(catSel.selectedOptions[0].dataset.disc || 0) : 0;
  const total   = Math.min(catDisc + promoDiscount, 90);
  const final   = base * (1 - total / 100);
  $('ps-base').textContent      = fmt(base);
  $('ps-cat-disc').textContent  = catDisc > 0 ? `-${catDisc}%` : '0%';
  $('ps-promo-disc').textContent = promoDiscount > 0 ? `-${promoDiscount}%` : '—';
  $('ps-total').textContent     = fmt(Math.round(final));
}

$('b-category').addEventListener('change', updatePriceSummary);

async function applyPromo() {
  const code = $('b-promo').value.trim().toUpperCase();
  if (!code) { toast('Введите промокод', 'err'); return; }
  const res = await api('validate_promo', `code=${code}`);
  if (!res.ok) { toast(res.msg, 'err'); promoDiscount = 0; updatePriceSummary(); return; }
  promoDiscount = res.discount_pct;
  toast(res.msg, 'ok');
  updatePriceSummary();
}

async function confirmBooking() {
  if (!selectedFlight) return;
  const fields = {
    'Имя': $('b-fname').value.trim(),
    'Фамилия': $('b-lname').value.trim(),
    'Email': $('b-email').value.trim(),
    'Паспорт': $('b-passport').value.trim(),
    'Дата рождения': $('b-birth').value
  };
  for (const [label, val] of Object.entries(fields)) {
    if (!val) { toast(`Заполните поле: ${label}`, 'err'); return; }
  }

  const btn = $('btn-confirm');
  btn.disabled = true;
  btn.innerHTML = '<span class="spinner"></span>Обработка…';

  // РЕГЕСТАРИЦЯ
  const regRes = await api('register_passenger', '', 'POST', {
    first_name: fields['Имя'],
    last_name: fields['Фамилия'],
    email: fields['Email'],
    phone: $('b-phone').value.trim() || null,
    passport_no: fields['Паспорт'],
    birth_date: fields['Дата рождения'],
    category_id: $('b-category').value || null
  });

  let passengerId;
  if (regRes.ok) {
    passengerId = regRes.id;
  } else if (regRes.msg && regRes.msg.includes('уже зарегистрирован')) {
    toast('Пассажир с таким email уже существует. Используйте другой email или свяжитесь с поддержкой.', 'err');
    btn.disabled = false; btn.innerHTML = '✈ Оформить билет'; return;
  } else {
    toast(regRes.msg || 'Ошибка регистрации', 'err');
    btn.disabled = false; btn.innerHTML = '✈ Оформить билет'; return;
  }

  const bookRes = await api('create_booking', '', 'POST', {
    passenger_id: passengerId,
    flight_id: selectedFlight.id,
    seat_class: selectedClass,
    promo_code: $('b-promo').value.trim().toUpperCase() || '',
    payment_method: $('b-payment').value
  });

  btn.disabled = false; btn.innerHTML = '✈ Оформить билет';

  if (!bookRes.ok) { toast(bookRes.msg || 'Ошибка бронирования', 'err'); return; }

  closeModal();
  toast(`✅ Бронирование оформлено! Номер: ${bookRes.booking_ref}. Итого: ${fmt(bookRes.final_price)}`, 'ok');
  loadStats();
  loadSchedule();
}

// ПОСИК СВОЕГО БИЛЕТА 
async function findBooking() {
  const ref = $('find-ref').value.trim().toUpperCase();
  if (!ref) { toast('Введите номер бронирования', 'err'); return; }

  const res = await api('booking', `ref=${ref}`);
  const box  = $('booking-result');
  if (!res.ok) { toast(res.msg, 'err'); box.style.display = 'none'; return; }

  const d = res.data;
  currentBookingRef = d.booking_ref;

  const statusRu = { pending: 'Ожидание', confirmed: 'Подтверждено', checked_in: 'Зарегистрирован', cancelled: 'Отменено', refunded: 'Возврат' };
  const payRu    = { pending: 'Ожидание', completed: 'Оплачено', failed: 'Ошибка', refunded: 'Возвращено' };

  $('br-content').innerHTML = `
    <div class="br-item"><span>Номер бронирования</span><strong style="color:var(--sky)">${d.booking_ref}</strong></div>
    <div class="br-item"><span>Статус</span>${statusRu[d.booking_status] || d.booking_status}</div>
    <div class="br-item"><span>Пассажир</span>${d.first_name} ${d.last_name}</div>
    <div class="br-item"><span>Email</span>${d.email}</div>
    <div class="br-item"><span>Рейс</span>${d.flight_number}</div>
    <div class="br-item"><span>Класс</span>${d.seat_class === 'economy' ? 'Эконом' : 'Бизнес'}</div>
    <div class="br-item"><span>Маршрут</span>${d.origin_city} → ${d.dest_city}</div>
    <div class="br-item"><span>Вылет</span>${fmtDT(d.departure_time)}</div>
    <div class="br-item"><span>Базовая цена</span>${fmt(d.base_price)}</div>
    <div class="br-item"><span>Скидка</span>${d.discount_pct}%</div>
    <div class="br-item"><span>Итого</span><strong style="color:var(--sky)">${fmt(d.final_price)}</strong></div>
    <div class="br-item"><span>Оплата</span>${payRu[d.payment_status] || d.payment_status || '—'}</div>`;

  box.style.display = 'block';
  $('btn-cancel-booking').style.display = ['cancelled', 'refunded'].includes(d.booking_status) ? 'none' : 'block';
}

async function cancelBooking() {
  if (!currentBookingRef) return;
  if (!confirm(`Отменить бронирование ${currentBookingRef}?`)) return;

  const res = await api('cancel_booking', '', 'POST', { booking_ref: currentBookingRef });
  toast(res.msg, res.ok ? 'ok' : 'err');
  if (res.ok) { findBooking(); loadStats(); }
}


document.addEventListener('DOMContentLoaded', async () => {
  
  const tomorrow = new Date();
  tomorrow.setDate(tomorrow.getDate() + 1);
  $('s-date').value = tomorrow.toISOString().slice(0, 10);

  await Promise.all([loadCities(), loadCategories(), loadStats(), loadSchedule()]);
});

const bookingModal = $('booking-modal');

if (bookingModal) {
  bookingModal.addEventListener('click', e => {
    if (e.target === bookingModal) closeModal();
  });
}
