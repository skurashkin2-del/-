(() => {
  'use strict';

  // ---------------- Constants & Defaults ----------------
  const STORAGE_KEY = 'MyPlan_PC_State_v1';
  const CONFIG_KEY = 'MyPlan_PC_CloudConfig_v1';

  const DEFAULT_CATEGORIES = [
    { id: 'all', name: 'Все', icon: 'tray.fill', colorHex: '#6366F1' },
    { id: 'russian', name: 'Русский язык', icon: 'textformat', colorHex: '#EF4444' },
    { id: 'math', name: 'Базовая математика', icon: 'function', colorHex: '#3B82F6' },
    { id: 'literature', name: 'Литература', icon: 'books.vertical.fill', colorHex: '#8B5CF6' },
    { id: 'social', name: 'Обществознание', icon: 'building.columns.fill', colorHex: '#10B981' },
    { id: 'journalism', name: 'Журналистика', icon: 'newspaper.fill', colorHex: '#F59E0B' }
  ];

  const PRESET_COLORS = [
    '#EF4444', '#F97316', '#EAB308', '#10B981',
    '#06B6D4', '#3B82F6', '#6366F1', '#8B5CF6', '#EC4899'
  ];

  const THEME_PRESETS = [
    { name: 'Индиго', hex: '#6366F1' },
    { name: 'Океан', hex: '#3B82F6' },
    { name: 'Изумруд', hex: '#10B981' },
    { name: 'Коралл', hex: '#F43F5E' },
    { name: 'Фиолет', hex: '#8B5CF6' },
    { name: 'Янтарь', hex: '#F59E0B' },
    { name: 'Бирюза', hex: '#14B8A6' },
    { name: 'Графит', hex: '#334155' }
  ];

  const WEEKDAYS_ORDERED = [
    { id: 2, short: 'Пн', full: 'Понедельник' },
    { id: 3, short: 'Вт', full: 'Вторник' },
    { id: 4, short: 'Ср', full: 'Среда' },
    { id: 5, short: 'Чт', full: 'Четверг' },
    { id: 6, short: 'Пт', full: 'Пятница' },
    { id: 7, short: 'Сб', full: 'Суббота' },
    { id: 1, short: 'Вс', full: 'Воскресенье' }
  ];

  // ---------------- App State ----------------
  let state = {
    updatedAt: 0,
    tasks: [],
    dayHighlights: [],
    courseBlocks: [],
    categories: [...DEFAULT_CATEGORIES]
  };

  let config = {
    firebaseURL: '',
    syncCode: '',
    autoSync: true,
    darkTheme: false,
    accentHex: '#6366F1',
    lastSyncTime: null
  };

  let ui = {
    tab: 'plan',
    selectedDate: new Date(),
    currentMonth: new Date(),
    filterStatus: 'all', // all | pending | completed
    selectedCategoryId: 'all',
    searchQuery: '',
    selectedHeatmapDay: null
  };

  let pushTimer = null;
  let syncInProgress = false;

  // ---------------- Helpers ----------------
  function uuid() {
    if (crypto && crypto.randomUUID) return crypto.randomUUID().toUpperCase();
    return 'XXXXXXXX-XXXX-4XXX-YXXX-XXXXXXXXXXXX'.replace(/[XY]/g, c => {
      const r = (Math.random() * 16) | 0;
      return (c === 'X' ? r : (r & 0x3) | 0x8).toString(16).toUpperCase();
    });
  }

  function esc(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function pad(n) { return String(n).padStart(2, '0'); }

  function dayKey(d) {
    const dt = new Date(d);
    return `${dt.getFullYear()}-${pad(dt.getMonth() + 1)}-${pad(dt.getDate())}`;
  }

  function isSameDay(d1, d2) {
    return dayKey(d1) === dayKey(d2);
  }

  function isToday(d) {
    return isSameDay(d, new Date());
  }

  function startOfDay(d) {
    const dt = new Date(d);
    dt.setHours(0, 0, 0, 0);
    return dt;
  }

  function toSwiftWeekday(date) {
    // JS getDay(): 0=Sun..6=Sat -> Swift Calendar.weekday: 1=Sun..7=Sat
    return new Date(date).getDay() + 1;
  }

  function getWeekDays(refDate) {
    const dt = startOfDay(refDate);
    const day = dt.getDay(); // 0 Sun..6 Sat
    const diffToMon = day === 0 ? -6 : 1 - day;
    const mon = new Date(dt);
    mon.setDate(dt.getDate() + diffToMon);
    const arr = [];
    for (let i = 0; i < 7; i++) {
      const d = new Date(mon);
      d.setDate(mon.getDate() + i);
      arr.push(d);
    }
    return arr;
  }

  function formatRuDate(date, opts) {
    const s = new Date(date).toLocaleDateString('ru-RU', opts);
    return s.charAt(0).toUpperCase() + s.slice(1);
  }

  function formatTime(date) {
    const d = new Date(date);
    return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  function dateToLocalInput(date) {
    const d = new Date(date);
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
  }

  function showToast(msg) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(el._t);
    el._t = setTimeout(() => { el.hidden = true; }, 2800);
  }

  function getCategory(id) {
    return state.categories.find(c => c.id === id) || state.categories.find(c => c.id !== 'all') || DEFAULT_CATEGORIES[1];
  }

  function getPriorityColor(p) {
    if (p === 'Срочный') return '#ef4444';
    if (p === 'Низкий') return '#3b82f6';
    return '#f59e0b';
  }

  // ---------------- Persistence & Cloud Sync ----------------
  function loadLocal() {
    try {
      const savedConfig = localStorage.getItem(CONFIG_KEY);
      if (savedConfig) config = { ...config, ...JSON.parse(savedConfig) };
    } catch {}

    // Pick up quick pair parameters ?db=...&code=...
    const params = new URLSearchParams(window.location.search);
    const qDb = params.get('db');
    const qCode = params.get('code');
    if (qDb && qCode) {
      config.firebaseURL = qDb;
      config.syncCode = qCode;
      config.autoSync = true;
      saveConfig();
      window.history.replaceState({}, document.title, window.location.pathname);
      showToast('Привязка к iPhone выполнена!');
    }

    try {
      const savedState = localStorage.getItem(STORAGE_KEY);
      if (savedState) {
        const parsed = JSON.parse(savedState);
        state = {
          updatedAt: parsed.updatedAt || 0,
          tasks: Array.isArray(parsed.tasks) ? parsed.tasks : [],
          dayHighlights: Array.isArray(parsed.dayHighlights) ? parsed.dayHighlights : [],
          courseBlocks: Array.isArray(parsed.courseBlocks) ? parsed.courseBlocks : [],
          categories: Array.isArray(parsed.categories) && parsed.categories.length ? parsed.categories : [...DEFAULT_CATEGORIES]
        };
      }
    } catch {}

    applyTheme();
  }

  function saveConfig() {
    localStorage.setItem(CONFIG_KEY, JSON.stringify(config));
  }

  function saveState(markChanged = true) {
    if (markChanged) {
      state.updatedAt = Date.now() / 1000;
    }
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
    updateBadges();
    if (markChanged && config.autoSync && isCloudConfigured()) {
      clearTimeout(pushTimer);
      pushTimer = setTimeout(() => pushToCloud(true), 800);
    }
  }

  function normalizeDbUrl(raw) {
    let s = (raw || '').trim();
    if (!s) return null;
    if (!/^https?:\/\//i.test(s)) s = 'https://' + s;
    try {
      const u = new URL(s);
      return `${u.protocol}//${u.host}`;
    } catch {
      return null;
    }
  }

  function sanitizeCode(raw) {
    return (raw || '').trim().replace(/[^a-zA-Z0-9_-]/g, '');
  }

  function isCloudConfigured() {
    return !!normalizeDbUrl(config.firebaseURL) && sanitizeCode(config.syncCode).length > 0;
  }

  function getEndpointUrl() {
    const base = normalizeDbUrl(config.firebaseURL);
    const code = sanitizeCode(config.syncCode);
    if (!base || !code) return null;
    return `${base}/rooms/${code}.json`;
  }

  function setSyncUI(status, text) {
    const dot = document.getElementById('syncDot');
    const label = document.getElementById('syncLabel');
    const timeEl = document.getElementById('syncTime');
    if (!dot || !label || !timeEl) return;

    dot.className = 'sync-dot ' + (status === 'ok' ? 'ok' : status === 'syncing' ? 'syncing' : status === 'err' ? 'err' : '');
    label.textContent = text;
    if (config.lastSyncTime) {
      timeEl.textContent = 'Синк: ' + formatTime(new Date(config.lastSyncTime));
    } else if (!isCloudConfigured()) {
      timeEl.textContent = 'Настрой Firebase в Настройках';
    } else {
      timeEl.textContent = 'Комната: ' + sanitizeCode(config.syncCode);
    }
  }

  async function syncWithCloud(silent = false) {
    const url = getEndpointUrl();
    if (!url) {
      setSyncUI('idle', 'Локальный режим');
      if (!silent) showToast('Сначала укажи URL Firebase и Код пары в Настройках');
      return;
    }
    if (syncInProgress) return;
    syncInProgress = true;
    setSyncUI('syncing', 'Синхронизация...');

    try {
      const res = await fetch(url, { cache: 'no-store' });
      if (!res.ok) throw new Error('HTTP ' + res.status);
      const remote = await res.json();

      if (!remote) {
        await pushToCloud(silent);
      } else {
        const remoteUpdated = Number(remote.updatedAt || 0);
        const localUpdated = Number(state.updatedAt || 0);
        if (remoteUpdated > localUpdated + 0.5) {
          applyRemotePayload(remote);
          config.lastSyncTime = Date.now();
          saveConfig();
          setSyncUI('ok', 'Синхронизировано');
          render();
          if (!silent) showToast('Обновлено с iPhone!');
        } else if (localUpdated > remoteUpdated + 0.5) {
          await pushToCloud(silent);
        } else {
          config.lastSyncTime = Date.now();
          saveConfig();
          setSyncUI('ok', 'Актуально');
        }
      }
    } catch (err) {
      setSyncUI('err', 'Ошибка сети');
      if (!silent) showToast('Ошибка синка: ' + err.message);
    } finally {
      syncInProgress = false;
    }
  }

  async function pushToCloud(silent = false) {
    const url = getEndpointUrl();
    if (!url) return false;
    setSyncUI('syncing', 'Отправка...');
    try {
      if (!state.updatedAt) state.updatedAt = Date.now() / 1000;
      const payload = {
        updatedAt: state.updatedAt,
        deviceName: 'Windows PC',
        tasks: state.tasks,
        dayHighlights: state.dayHighlights,
        courseBlocks: state.courseBlocks,
        categories: state.categories
      };
      const res = await fetch(url, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
      });
      if (!res.ok) throw new Error('HTTP ' + res.status);
      config.lastSyncTime = Date.now();
      saveConfig();
      setSyncUI('ok', 'Синхронизировано');
      if (!silent) showToast('Отправлено в облако!');
      return true;
    } catch (err) {
      setSyncUI('err', 'Ошибка отправки');
      if (!silent) showToast('Ошибка: ' + err.message);
      return false;
    }
  }

  async function forcePullFromCloud() {
    const url = getEndpointUrl();
    if (!url) return;
    setSyncUI('syncing', 'Загрузка...');
    try {
      const res = await fetch(url, { cache: 'no-store' });
      if (!res.ok) throw new Error('HTTP ' + res.status);
      const remote = await res.json();
      if (!remote) {
        showToast('В облаке пока нет данных');
        setSyncUI('ok', 'Облако пусто');
        return;
      }
      applyRemotePayload(remote);
      config.lastSyncTime = Date.now();
      saveConfig();
      setSyncUI('ok', 'Загружено');
      render();
      showToast('Загружено из облака!');
    } catch (err) {
      setSyncUI('err', 'Ошибка загрузки');
      showToast('Ошибка: ' + err.message);
    }
  }

  function applyRemotePayload(remote) {
    let cats = Array.isArray(remote.categories) && remote.categories.length ? remote.categories : [...DEFAULT_CATEGORIES];
    if (!cats.some(c => c.id === 'all')) cats.unshift(DEFAULT_CATEGORIES[0]);
    state.categories = cats;
    state.tasks = Array.isArray(remote.tasks) ? remote.tasks : [];
    state.dayHighlights = Array.isArray(remote.dayHighlights) ? remote.dayHighlights : [];
    state.courseBlocks = Array.isArray(remote.courseBlocks) ? remote.courseBlocks : [];
    state.updatedAt = Number(remote.updatedAt || Date.now() / 1000);
    saveState(false);
  }

  // ---------------- Domain Logic (matching TaskManager.swift) ----------------
  function getTasksForDate(date, categoryId = 'all') {
    const targetKey = dayKey(date);
    return state.tasks
      .filter(t => !t.isUnscheduled && dayKey(t.dueDate) === targetKey && (categoryId === 'all' || t.categoryId === categoryId))
      .sort((a, b) => {
        if (!!a.isCompleted !== !!b.isCompleted) return a.isCompleted ? 1 : -1;
        return new Date(a.dueDate) - new Date(b.dueDate);
      });
  }

  function getOverdueTasks() {
    const todayStart = startOfDay(new Date());
    return state.tasks
      .filter(t => !t.isUnscheduled && !t.isCompleted && new Date(t.dueDate) < todayStart)
      .sort((a, b) => new Date(a.dueDate) - new Date(b.dueDate));
  }

  function rolloverOverdue() {
    const now = new Date();
    const todayStart = startOfDay(now);
    state.tasks.forEach(t => {
      if (!t.isUnscheduled && !t.isCompleted && new Date(t.dueDate) < todayStart) {
        const old = new Date(t.dueDate);
        const updated = new Date(now);
        updated.setHours(old.getHours(), old.getMinutes(), 0, 0);
        t.dueDate = updated.toISOString();
      }
    });
    saveState(true);
    render();
    showToast('Просроченные задачи перенесены на сегодня');
  }

  function toggleTaskCompletion(taskId) {
    const task = state.tasks.find(t => t.id === taskId);
    if (!task) return;
    const willComplete = !task.isCompleted;
    task.isCompleted = willComplete;

    if (willComplete && task.recurrence && task.recurrence !== 'Без повтора') {
      const nextDate = computeNextRecurrenceDate(new Date(task.dueDate), task.recurrence);
      if (nextDate) {
        const cloned = {
          id: uuid(),
          title: task.title,
          notes: task.notes || '',
          dueDate: nextDate.toISOString(),
          isCompleted: false,
          priority: task.priority || 'Обычный',
          createdAt: new Date().toISOString(),
          hasReminder: false,
          reminderDate: null,
          recurrence: task.recurrence,
          categoryId: task.categoryId,
          subtasks: (task.subtasks || []).map(s => ({ id: uuid(), title: s.title, isCompleted: false })),
          isUnscheduled: false
        };
        state.tasks.push(cloned);
      }
    }
    saveState(true);
    render();
  }

  function computeNextRecurrenceDate(date, rule) {
    const d = new Date(date);
    if (rule === 'Каждый день') d.setDate(d.getDate() + 1);
    else if (rule === 'По будням') {
      do { d.setDate(d.getDate() + 1); } while (d.getDay() === 0 || d.getDay() === 6);
    } else if (rule === 'Каждую неделю') d.setDate(d.getDate() + 7);
    else if (rule === 'Каждый месяц') d.setMonth(d.getMonth() + 1);
    else return null;
    return d;
  }

  function toggleSubtask(taskId, subId) {
    const task = state.tasks.find(t => t.id === taskId);
    if (!task || !task.subtasks) return;
    const sub = task.subtasks.find(s => s.id === subId);
    if (sub) {
      sub.isCompleted = !sub.isCompleted;
      saveState(true);
      render();
    }
  }

  function deleteTask(taskId) {
    state.tasks = state.tasks.filter(t => t.id !== taskId);
    saveState(true);
    render();
  }

  function moveTaskToBacklog(taskId) {
    const task = state.tasks.find(t => t.id === taskId);
    if (!task) return;
    task.isUnscheduled = true;
    task.hasReminder = false;
    task.recurrence = 'Без повтора';
    saveState(true);
    render();
    showToast('Убрано в «Без даты»');
  }

  function scheduleBacklogTask(taskId, targetDate) {
    const task = state.tasks.find(t => t.id === taskId);
    if (!task) return;
    const old = new Date(task.dueDate);
    const dt = new Date(targetDate);
    dt.setHours(old.getHours() || 12, old.getMinutes() || 0, 0, 0);
    task.isUnscheduled = false;
    task.dueDate = dt.toISOString();
    saveState(true);
    render();
    showToast('Задача перенесена в календарь');
  }

  function getHighlightForDate(date) {
    const k = dayKey(date);
    return state.dayHighlights.find(h => h.id === k) || null;
  }

  function setHighlightForDate(date, title, colorHex) {
    const k = dayKey(date);
    const trimmed = (title || '').trim();
    if (!trimmed) {
      state.dayHighlights = state.dayHighlights.filter(h => h.id !== k);
    } else {
      const idx = state.dayHighlights.findIndex(h => h.id === k);
      const item = { id: k, title: trimmed, colorHex };
      if (idx >= 0) state.dayHighlights[idx] = item;
      else state.dayHighlights.push(item);
    }
    saveState(true);
    render();
  }

  function getCourseBlocksForDate(date) {
    const wd = toSwiftWeekday(date);
    return state.courseBlocks
      .filter(b => b.weekday === wd)
      .sort((a, b) => (a.startHour * 60 + a.startMinute) - (b.startHour * 60 + b.startMinute));
  }

  function getStreak() {
    let streak = 0;
    let check = startOfDay(new Date());
    const hasToday = state.tasks.some(t => !t.isUnscheduled && t.isCompleted && isSameDay(t.dueDate, check));
    if (hasToday) {
      streak++;
      check.setDate(check.getDate() - 1);
    } else {
      check.setDate(check.getDate() - 1);
    }
    for (let i = 0; i < 365; i++) {
      const hasDay = state.tasks.some(t => !t.isUnscheduled && t.isCompleted && isSameDay(t.dueDate, check));
      if (hasDay) {
        streak++;
        check.setDate(check.getDate() - 1);
      } else {
        break;
      }
    }
    return streak;
  }

  function recentTitlesForCategory(catId) {
    const seen = new Set();
    const res = [];
    const sorted = [...state.tasks]
      .filter(t => t.categoryId === catId)
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
    for (const t of sorted) {
      const title = (t.title || '').trim();
      if (title && title !== 'Занятие' && !seen.has(title)) {
        seen.add(title);
        res.push(title);
        if (res.length >= 4) break;
      }
    }
    return res;
  }

  // ---------------- Theme ----------------
  function applyTheme() {
    document.body.classList.toggle('dark', !!config.darkTheme);
    const hex = config.accentHex || '#6366F1';
    document.documentElement.style.setProperty('--accent', hex);
    // Soft alpha
    const rgb = hexToRgb(hex);
    if (rgb) {
      document.documentElement.style.setProperty('--accent-soft', `rgba(${rgb.r}, ${rgb.g}, ${rgb.b}, 0.14)`);
    }
  }

  function hexToRgb(hex) {
    const clean = (hex || '').replace('#', '');
    if (clean.length !== 6) return null;
    const num = parseInt(clean, 16);
    return { r: (num >> 16) & 255, g: (num >> 8) & 255, b: num & 255 };
  }

  function updateBadges() {
    const badge = document.getElementById('backlogBadge');
    const pendingBacklog = state.tasks.filter(t => t.isUnscheduled && !t.isCompleted).length;
    if (badge) {
      badge.textContent = pendingBacklog;
      badge.hidden = pendingBacklog === 0;
    }
  }

  // ---------------- Rendering Views ----------------
  function render() {
    document.querySelectorAll('.nav-item, .mnav-item').forEach(btn => {
      btn.classList.toggle('active', btn.dataset.tab === ui.tab);
    });
    updateBadges();

    const container = document.getElementById('mainContent');
    if (ui.tab === 'plan') container.innerHTML = renderPlanTab();
    else if (ui.tab === 'calendar') container.innerHTML = renderCalendarTab();
    else if (ui.tab === 'backlog') container.innerHTML = renderBacklogTab();
    else if (ui.tab === 'courses') container.innerHTML = renderCoursesTab();
    else if (ui.tab === 'stats') container.innerHTML = renderStatsTab();
    else if (ui.tab === 'settings') container.innerHTML = renderSettingsTab();

    bindDynamicEvents();
  }

  function renderCategoryBar() {
    return `
      <div class="pills-row">
        ${state.categories.map(cat => {
          const active = ui.selectedCategoryId === cat.id;
          return `<button class="pill ${active ? 'active' : ''}" data-cat="${esc(cat.id)}" style="${active ? `background:${esc(cat.colorHex)};` : ''}">
            <span style="display:inline-block;width:8px;height:8px;border-radius:50%;background:${active ? '#fff' : esc(cat.colorHex)};"></span>
            ${esc(cat.name)}
          </button>`;
        }).join('')}
      </div>
    `;
  }

  function renderTaskCard(task, showBacklogAction = true) {
    const cat = getCategory(task.categoryId);
    const prColor = getPriorityColor(task.priority);
    const doneSub = (task.subtasks || []).filter(s => s.isCompleted).length;
    const totalSub = (task.subtasks || []).length;

    return `
      <div class="task-card">
        <div class="task-row-top">
          <button class="task-check ${task.isCompleted ? 'done' : ''}" data-toggle-task="${esc(task.id)}">
            ${task.isCompleted ? '✓' : ''}
          </button>
          <div class="task-main">
            <div class="task-title-line">
              <span class="task-title ${task.isCompleted ? 'done' : ''}">${esc(task.title)}</span>
              ${cat && cat.id !== 'all' ? `<span class="badge" style="background:${esc(cat.colorHex)}22;color:${esc(cat.colorHex)};">${esc(cat.name)}</span>` : ''}
              <span class="badge" style="background:${prColor}22;color:${prColor};">${esc(task.priority || 'Обычный')}</span>
            </div>
            ${task.notes ? `<div class="task-notes">${esc(task.notes)}</div>` : ''}
            <div class="task-meta">
              ${!task.isUnscheduled ? `<span>🕒 ${formatTime(task.dueDate)}</span>` : '<span>📥 Без даты</span>'}
              ${task.recurrence && task.recurrence !== 'Без повтора' ? `<span>🔁 ${esc(task.recurrence)}</span>` : ''}
              ${totalSub > 0 ? `<span>☑️ ${doneSub}/${totalSub}</span>` : ''}
            </div>
          </div>
          <div class="task-actions">
            ${task.isUnscheduled ? `<button class="btn btn-soft btn-sm" data-schedule-task="${esc(task.id)}" title="Поставить на дату">📅 На дату</button>` : ''}
            ${showBacklogAction && !task.isUnscheduled ? `<button class="btn btn-ghost btn-sm" data-to-backlog="${esc(task.id)}" title="Убрать в Без даты">📥</button>` : ''}
            <button class="btn btn-ghost btn-sm" data-edit-task="${esc(task.id)}" title="Редактировать">✏️</button>
            <button class="btn btn-danger btn-sm" data-delete-task="${esc(task.id)}" title="Удалить">🗑</button>
          </div>
        </div>
        ${totalSub > 0 ? `
          <div class="subtasks-box">
            ${task.subtasks.map(sub => `
              <div class="subtask-item ${sub.isCompleted ? 'done' : ''}" data-toggle-sub="${esc(task.id)}|${esc(sub.id)}">
                <span>${sub.isCompleted ? '✅' : '⬜️'}</span>
                <span>${esc(sub.title)}</span>
              </div>
            `).join('')}
          </div>
        ` : ''}
      </div>
    `;
  }

  // ---- Tab 1: Plan ----
  function renderPlanTab() {
    const weekDays = getWeekDays(ui.selectedDate);
    const overdue = getOverdueTasks();
    const dayTasksAll = getTasksForDate(ui.selectedDate, ui.selectedCategoryId);
    const filteredTasks = dayTasksAll.filter(t => {
      const qMatch = !ui.searchQuery || (t.title + ' ' + (t.notes || '')).toLowerCase().includes(ui.searchQuery.toLowerCase());
      if (!qMatch) return false;
      if (ui.filterStatus === 'pending') return !t.isCompleted;
      if (ui.filterStatus === 'completed') return t.isCompleted;
      return true;
    });
    const todayCourses = getCourseBlocksForDate(ui.selectedDate);
    const streak = getStreak();
    const totalDay = getTasksForDate(ui.selectedDate).length;
    const doneDay = getTasksForDate(ui.selectedDate).filter(t => t.isCompleted).length;

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">${formatRuDate(ui.selectedDate, { weekday: 'long', day: 'numeric', month: 'long' })}</h1>
          <div class="page-sub">
            ${totalDay > 0 ? `Выполнено ${doneDay} из ${totalDay}` : 'Дел на этот день нет'}
            ${streak > 0 ? ` • 🔥 Серия: ${streak} дн.` : ''}
          </div>
        </div>
        <div class="header-actions">
          <input type="search" id="searchInput" class="form-input" style="width:180px;padding:7px 10px;" placeholder="Поиск..." value="${esc(ui.searchQuery)}" />
          <button class="btn btn-ghost" id="btnCopySchedule">📋 Копировать</button>
          <button class="btn btn-primary" id="btnAddDayTask">+ Новая задача</button>
        </div>
      </div>

      ${overdue.length > 0 ? `
        <div class="overdue-banner">
          <span>⚠️ Есть ${overdue.length} невыполненных дел с прошлых дней</span>
          <button class="btn btn-primary btn-sm" id="btnRollover">Перенести на сегодня</button>
        </div>
      ` : ''}

      <div class="card">
        <div style="display:flex;align-items:center;justify-content:space-between;">
          <strong>${formatRuDate(ui.selectedDate, { month: 'long', year: 'numeric' })}</strong>
          <div style="display:flex;gap:6px;">
            <button class="btn btn-ghost btn-sm" id="btnPrevWeek">◀</button>
            <button class="btn btn-soft btn-sm" id="btnTodayWeek">Сегодня</button>
            <button class="btn btn-ghost btn-sm" id="btnNextWeek">▶</button>
          </div>
        </div>
        <div class="week-strip">
          ${weekDays.map(d => {
            const count = getTasksForDate(d).filter(t => !t.isCompleted).length;
            const total = getTasksForDate(d).length;
            const sel = isSameDay(d, ui.selectedDate);
            const td = isToday(d);
            const wd = formatRuDate(d, { weekday: 'short' });
            return `
              <button class="week-day ${sel ? 'selected' : ''} ${td ? 'today' : ''}" data-pick-date="${dayKey(d)}">
                <span class="week-day-name">${esc(wd)}</span>
                <span class="week-day-num">${d.getDate()}</span>
                <span class="week-day-dot">${count > 0 ? count : (total > 0 ? '✓' : '·')}</span>
              </button>
            `;
          }).join('')}
        </div>
      </div>

      ${renderCategoryBar()}

      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;flex-wrap:wrap;gap:8px;">
        <div class="segmented">
          <button class="seg-btn ${ui.filterStatus === 'all' ? 'active' : ''}" data-filter="all">Все</button>
          <button class="seg-btn ${ui.filterStatus === 'pending' ? 'active' : ''}" data-filter="pending">В процессе</button>
          <button class="seg-btn ${ui.filterStatus === 'completed' ? 'active' : ''}" data-filter="completed">Готово</button>
        </div>
      </div>

      ${todayCourses.length > 0 ? `
        <div class="courses-strip">
          <div style="font-size:12px;font-weight:700;color:var(--text-sec);align-self:center;">🕒 Курсы сегодня:</div>
          ${todayCourses.map(b => {
            const c = getCategory(b.categoryId);
            return `<div class="course-chip">
              <span style="width:8px;height:8px;border-radius:50%;background:${esc(c.colorHex)};"></span>
              <span style="color:${esc(c.colorHex)};font-weight:700;">${pad(b.startHour)}:${pad(b.startMinute)}–${pad(b.endHour)}:${pad(b.endMinute)}</span>
              <span>${esc(b.title)}</span>
            </div>`;
          }).join('')}
        </div>
      ` : ''}

      <div class="task-list">
        ${filteredTasks.length === 0
          ? `<div class="card" style="text-align:center;color:var(--text-sec);padding:34px;">На этот день задач нет. Нажми «+ Новая задача», чтобы запланировать.</div>`
          : filteredTasks.map(t => renderTaskCard(t, true)).join('')}
      </div>
    `;
  }

  // ---- Tab 2: Monthly Calendar ----
  function renderCalendarTab() {
    const year = ui.currentMonth.getFullYear();
    const month = ui.currentMonth.getMonth();
    const first = new Date(year, month, 1);
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const firstDow = first.getDay(); // 0=Sun..6=Sat
    const leadingEmpty = (firstDow + 6) % 7; // Mon=0..Sun=6
    const cells = Array(leadingEmpty).fill(null);
    for (let d = 1; d <= daysInMonth; d++) cells.push(new Date(year, month, d));
    while (cells.length % 7 !== 0) cells.push(null);

    const monthTitle = formatRuDate(ui.currentMonth, { month: 'long', year: 'numeric' });
    const monthHighlights = state.dayHighlights
      .filter(h => h.id.startsWith(`${year}-${pad(month + 1)}-`))
      .sort((a, b) => a.id.localeCompare(b.id));

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">${esc(monthTitle)}</h1>
          <div class="page-sub">Нажми на любой день, чтобы открыть задачи или выделить дату цветом</div>
        </div>
        <div class="header-actions">
          <button class="btn btn-ghost btn-sm" id="btnPrevMonth">◀</button>
          <button class="btn btn-soft btn-sm" id="btnTodayMonth">Сегодня</button>
          <button class="btn btn-ghost btn-sm" id="btnNextMonth">▶</button>
          <button class="btn btn-ghost" id="btnPrintMonth">🖨 Печать / PDF</button>
        </div>
      </div>

      ${renderCategoryBar()}

      <div class="card">
        <div class="month-grid-wrap">
          ${['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'].map((w, idx) => `<div class="month-weekday ${idx >= 5 ? 'weekend' : ''}">${w}</div>`).join('')}
          ${cells.map(date => {
            if (!date) return `<div class="month-cell empty"></div>`;
            const mark = getHighlightForDate(date);
            const tasks = getTasksForDate(date, ui.selectedCategoryId);
            const maxVisible = mark ? 2 : 3;
            const bgStyle = mark ? `background:${esc(mark.colorHex)}22;border-color:${esc(mark.colorHex)}aa;` : '';
            return `
              <div class="month-cell ${isToday(date) ? 'today' : ''}" style="${bgStyle}" data-open-day="${dayKey(date)}">
                <div class="month-cell-head">
                  <span class="month-day-badge">${date.getDate()}</span>
                  ${tasks.length > 0 ? `<span style="font-size:10px;color:var(--text-sec);">${tasks.filter(t => t.isCompleted).length}/${tasks.length}</span>` : ''}
                </div>
                ${mark ? `<div class="month-event-tag" style="background:${esc(mark.colorHex)};">${esc(mark.title)}</div>` : ''}
                ${tasks.slice(0, maxVisible).map(t => {
                  const cat = getCategory(t.categoryId);
                  return `<div class="month-task-pill ${t.isCompleted ? 'done' : ''}" style="background:${esc(cat.colorHex)}20;">
                    <span style="width:6px;height:6px;border-radius:50%;flex-shrink:0;background:${t.isCompleted ? '#10b981' : esc(cat.colorHex)};"></span>
                    <span style="overflow:hidden;text-overflow:ellipsis;">${esc(t.title)}</span>
                  </div>`;
                }).join('')}
                ${tasks.length > maxVisible ? `<div style="font-size:10px;font-weight:700;color:var(--text-sec);">+${tasks.length - maxVisible} ещё</div>` : ''}
              </div>
            `;
          }).join('')}
        </div>
      </div>

      <div class="card no-print">
        <h3 style="margin:0 0 10px;font-size:15px;">Отмеченные дни в этом месяце</h3>
        ${monthHighlights.length === 0
          ? `<div style="font-size:13px;color:var(--text-sec);">Пока нет отмеченных событий. Кликни по любой дате (например, 31 декабря), чтобы выделить её цветом и подписать.</div>`
          : `<div style="display:flex;flex-wrap:wrap;gap:10px;">
              ${monthHighlights.map(m => `
                <button class="btn btn-ghost" data-open-day="${esc(m.id)}" style="border-color:${esc(m.colorHex)};background:${esc(m.colorHex)}16;">
                  <span style="width:10px;height:10px;border-radius:50%;background:${esc(m.colorHex)};"></span>
                  <span>${esc(m.id.split('-')[2])}.${esc(m.id.split('-')[1])} — <strong>${esc(m.title)}</strong></span>
                </button>
              `).join('')}
            </div>`
        }
      </div>
    `;
  }

  // ---- Tab 3: Backlog ----
  function renderBacklogTab() {
    const items = state.tasks
      .filter(t => t.isUnscheduled && (ui.selectedCategoryId === 'all' || t.categoryId === ui.selectedCategoryId))
      .sort((a, b) => (!!a.isCompleted !== !!b.isCompleted ? (a.isCompleted ? 1 : -1) : new Date(b.createdAt) - new Date(a.createdAt)));

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Полочка «Без даты»</h1>
          <div class="page-sub">Задачи и планы без конкретной даты. Переноси на календарь, когда будет удобно.</div>
        </div>
        <button class="btn btn-primary" id="btnAddBacklog">+ Добавить без даты</button>
      </div>
      ${renderCategoryBar()}
      <div class="task-list">
        ${items.length === 0
          ? `<div class="card" style="text-align:center;color:var(--text-sec);padding:34px;">Здесь пока пусто.</div>`
          : items.map(t => renderTaskCard(t, false)).join('')}
      </div>
    `;
  }

  // ---- Tab 4: Courses ----
  function renderCoursesTab() {
    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Постоянное расписание курсов</h1>
          <div class="page-sub">Регулярные уроки, курсы и тренировки по дням недели</div>
        </div>
        <button class="btn btn-primary" id="btnAddCourse">+ Добавить занятие</button>
      </div>
      <div class="courses-grid">
        ${WEEKDAYS_ORDERED.map(w => {
          const blocks = state.courseBlocks
            .filter(b => b.weekday === w.id)
            .sort((a, b) => (a.startHour * 60 + a.startMinute) - (b.startHour * 60 + b.startMinute));
          return `
            <div class="card">
              <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
                <strong>${w.full}</strong>
                <button class="btn btn-soft btn-sm" data-add-course-day="${w.id}">+</button>
              </div>
              ${blocks.length === 0
                ? `<div style="font-size:13px;color:var(--text-sec);">Свободный день</div>`
                : blocks.map(b => {
                    const c = getCategory(b.categoryId);
                    return `<div style="padding:9px 10px;border-radius:10px;background:var(--bg);margin-bottom:8px;border-left:4px solid ${esc(c.colorHex)};display:flex;justify-content:space-between;align-items:center;gap:8px;">
                      <div>
                        <div style="font-weight:700;font-size:13px;">${esc(b.title)}</div>
                        <div style="font-size:12px;color:var(--text-sec);">${pad(b.startHour)}:${pad(b.startMinute)} – ${pad(b.endHour)}:${pad(b.endMinute)} • ${esc(c.name)}</div>
                        ${b.location ? `<div style="font-size:11px;color:var(--text-sec);">📍 ${esc(b.location)}</div>` : ''}
                      </div>
                      <div style="display:flex;gap:4px;">
                        <button class="btn btn-ghost btn-sm" data-edit-course="${esc(b.id)}">✏️</button>
                        <button class="btn btn-danger btn-sm" data-del-course="${esc(b.id)}">🗑</button>
                      </div>
                    </div>`;
                  }).join('')}
            </div>
          `;
        }).join('')}
      </div>
    `;
  }

  // ---- Tab 5: Stats ----
  function renderStatsTab() {
    const total = state.tasks.length;
    const completed = state.tasks.filter(t => t.isCompleted).length;
    const rate = total ? Math.round((completed / total) * 100) : 0;
    const streak = getStreak();

    // Last 7 days
    const today = startOfDay(new Date());
    const last7 = [];
    for (let i = 6; i >= 0; i--) {
      const d = new Date(today);
      d.setDate(today.getDate() - i);
      const cnt = state.tasks.filter(t => !t.isUnscheduled && t.isCompleted && isSameDay(t.dueDate, d)).length;
      last7.push({ label: formatRuDate(d, { weekday: 'short' }), cnt });
    }
    const max7 = Math.max(1, ...last7.map(x => x.cnt));

    // Heatmap 52 weeks
    const countsByDay = {};
    state.tasks.filter(t => !t.isUnscheduled && t.isCompleted).forEach(t => {
      const k = dayKey(t.dueDate);
      countsByDay[k] = (countsByDay[k] || 0) + 1;
    });
    const curWeekStart = getWeekDays(today)[0];
    const firstStart = new Date(curWeekStart);
    firstStart.setDate(curWeekStart.getDate() - 7 * 51);
    const weeks = [];
    for (let w = 0; w < 52; w++) {
      const col = [];
      for (let d = 0; d < 7; d++) {
        const dt = new Date(firstStart);
        dt.setDate(firstStart.getDate() + w * 7 + d);
        const k = dayKey(dt);
        const future = dt > today;
        col.push({ key: k, date: dt, cnt: future ? 0 : (countsByDay[k] || 0), future });
      }
      weeks.push(col);
    }

    const rgb = hexToRgb(config.accentHex || '#6366F1') || { r: 99, g: 102, b: 241 };
    const heatBg = (cnt, future) => {
      if (future) return 'transparent';
      if (cnt === 0) return 'var(--border)';
      if (cnt === 1) return `rgba(${rgb.r},${rgb.g},${rgb.b},0.32)`;
      if (cnt === 2) return `rgba(${rgb.r},${rgb.g},${rgb.b},0.56)`;
      if (cnt <= 4) return `rgba(${rgb.r},${rgb.g},${rgb.b},0.78)`;
      return `rgba(${rgb.r},${rgb.g},${rgb.b},1)`;
    };

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Продуктивность</h1>
          <div class="page-sub">Твоя активность по дням и предметам</div>
        </div>
      </div>

      <div class="stats-summary">
        <div class="stat-box"><div class="stat-label">🔥 Серия дней</div><div class="stat-value">${streak}</div></div>
        <div class="stat-box"><div class="stat-label">✅ Завершено</div><div class="stat-value">${completed}</div></div>
        <div class="stat-box"><div class="stat-label">📈 Успешность</div><div class="stat-value">${rate}%</div></div>
        <div class="stat-box"><div class="stat-label">📋 Всего задач</div><div class="stat-value">${total}</div></div>
      </div>

      <div class="card">
        <h3 style="margin:0 0 8px;font-size:15px;">Активность за последние 7 дней</h3>
        <div class="bar-chart">
          ${last7.map(item => `
            <div class="bar-col">
              <small style="font-weight:700;">${item.cnt}</small>
              <div class="bar-fill" style="height:${Math.max(8, Math.round((item.cnt / max7) * 110))}px;opacity:${item.cnt > 0 ? 1 : 0.2};"></div>
              <small style="color:var(--text-sec);">${esc(item.label)}</small>
            </div>
          `).join('')}
        </div>
      </div>

      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;flex-wrap:wrap;gap:8px;">
          <h3 style="margin:0;font-size:15px;">Годовая тепловая карта (52 недели)</h3>
          <span style="font-size:12px;color:var(--text-sec);" id="heatmapSelectionText">${ui.selectedHeatmapDay || 'Кликни по клетке дня'}</span>
        </div>
        <div class="heatmap-scroll">
          <div class="heatmap-grid">
            ${weeks.map(col => `
              <div class="heatmap-col">
                ${col.map(c => `<div class="heatmap-cell" style="background:${heatBg(c.cnt, c.future)};" title="${c.key}: ${c.cnt}" data-heat-info="${esc(formatRuDate(c.date, { day: 'numeric', month: 'long', year: 'numeric' }))}: выполнено ${c.cnt}"></div>`).join('')}
              </div>
            `).join('')}
          </div>
        </div>
      </div>
    `;
  }

  // ---- Tab 6: Settings & Cloud Sync & Category Editor ----
  function renderSettingsTab() {
    const editableCats = state.categories.filter(c => c.id !== 'all');
    const quickLink = isCloudConfigured()
      ? `${window.location.origin}${window.location.pathname}?db=${encodeURIComponent(normalizeDbUrl(config.firebaseURL))}&code=${encodeURIComponent(sanitizeCode(config.syncCode))}`
      : '';

    return `
      <div class="page-header">
        <div>
          <h1 class="page-title">Настройки и Связь с iPhone</h1>
          <div class="page-sub">Подключение облачной базы Firebase, тема и редактор предметов</div>
        </div>
      </div>

      <div class="card">
        <h3 style="margin:0 0 12px;font-size:16px;">🔗 Облачная синхронизация (Firebase Realtime Database)</h3>
        <div class="form-group">
          <label class="form-label">URL базы Firebase</label>
          <input type="text" id="cfgDbUrl" class="form-input" placeholder="https://my-plan-default-rtdb.firebaseio.com" value="${esc(config.firebaseURL)}" />
        </div>
        <div class="form-group">
          <label class="form-label">Секретный код пары (должен совпадать с iPhone)</label>
          <div style="display:flex;gap:8px;">
            <input type="text" id="cfgSyncCode" class="form-input" placeholder="plan-a7x9-2k4m" value="${esc(config.syncCode)}" />
            <button class="btn btn-soft" id="btnGenCode">Создать код</button>
          </div>
        </div>
        <div class="form-group" style="display:flex;align-items:center;gap:8px;">
          <input type="checkbox" id="cfgAutoSync" ${config.autoSync ? 'checked' : ''} />
          <label for="cfgAutoSync" style="font-size:14px;font-weight:600;">Автоматически синхронизировать при изменениях и каждые 8 сек</label>
        </div>

        <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px;">
          <button class="btn btn-primary" id="btnSaveCloud">💾 Сохранить и синхронизировать</button>
          <button class="btn btn-ghost" id="btnForcePush">⬆️ Отправить с ПК ➔ на iPhone</button>
          <button class="btn btn-ghost" id="btnForcePull">⬇️ Скачать с iPhone ➔ на ПК</button>
          ${quickLink ? `<button class="btn btn-soft" id="btnCopyPcLink">🔗 Копировать быструю ссылку</button>` : ''}
        </div>
      </div>

      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;">
          <h3 style="margin:0;font-size:16px;">📚 Редактор предметов</h3>
          <button class="btn btn-primary btn-sm" id="btnAddCategory">+ Добавить предмет</button>
        </div>
        <div style="display:grid;grid-template-columns:repeat(auto-fill, minmax(220px, 1fr));gap:10px;">
          ${editableCats.map(cat => `
            <div style="padding:10px 12px;border-radius:12px;background:var(--bg);display:flex;align-items:center;justify-content:space-between;gap:8px;">
              <div style="display:flex;align-items:center;gap:8px;">
                <span style="width:12px;height:12px;border-radius:50%;background:${esc(cat.colorHex)};"></span>
                <strong style="font-size:14px;">${esc(cat.name)}</strong>
              </div>
              <div style="display:flex;gap:4px;">
                <button class="btn btn-ghost btn-sm" data-edit-cat="${esc(cat.id)}">✏️</button>
                ${editableCats.length > 1 ? `<button class="btn btn-danger btn-sm" data-del-cat="${esc(cat.id)}">🗑</button>` : ''}
              </div>
            </div>
          `).join('')}
        </div>
      </div>

      <div class="card">
        <h3 style="margin:0 0 12px;font-size:16px;">🎨 Тема оформления на ПК</h3>
        <div class="color-swatches" style="margin-bottom:12px;">
          ${THEME_PRESETS.map(p => `<button class="swatch ${(config.accentHex || '').toUpperCase() === p.hex.toUpperCase() ? 'active' : ''}" data-pick-theme="${p.hex}" style="background:${p.hex};" title="${p.name}"></button>`).join('')}
          <input type="color" id="customThemeColor" value="${esc(config.accentHex || '#6366F1')}" title="Свой цвет" />
        </div>
        <button class="btn btn-ghost" id="btnThemeModeSettings">${config.darkTheme ? '☀️ Включить светлую тему' : '🌙 Включить тёмную тему'}</button>
      </div>
    `;
  }

  // ---------------- Modals ----------------
  function openModal(html) {
    const bd = document.getElementById('modalBackdrop');
    const card = document.getElementById('modalCard');
    card.innerHTML = html;
    bd.hidden = false;
  }

  function closeModal() {
    document.getElementById('modalBackdrop').hidden = true;
  }

  function openTaskModal(editingId = null, presetDate = null, presetUnscheduled = false) {
    const task = editingId ? state.tasks.find(t => t.id === editingId) : null;
    const isEdit = !!task;
    const editableCats = state.categories.filter(c => c.id !== 'all');
    const defaultCatId = task ? task.categoryId : (editableCats[0]?.id || 'russian');
    const baseDate = task ? new Date(task.dueDate) : (presetDate ? new Date(presetDate) : new Date(ui.selectedDate));
    const isUnscheduled = task ? !!task.isUnscheduled : presetUnscheduled;
    const isWeekly = task ? task.recurrence === 'Каждую неделю' : false;
    const recent = !isEdit ? recentTitlesForCategory(defaultCatId) : [];

    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">${isEdit ? 'Редактировать задачу' : 'Новая задача'}</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>
      <div class="form-group">
        <label class="form-label">Название</label>
        <input type="text" id="mTitle" class="form-input" placeholder="Что нужно сделать?" value="${esc(task ? task.title : '')}" />
      </div>
      ${!isEdit ? `
        <div class="form-group" id="quickFillWrap">
          <div style="font-size:11px;color:var(--text-sec);margin-bottom:5px;">⚡ Быстрое заполнение:</div>
          <div style="display:flex;gap:6px;flex-wrap:wrap;" id="quickFillChips">
            <button type="button" class="pill" data-qf="Занятие">Занятие</button>
            ${recent.map(r => `<button type="button" class="pill" data-qf="${esc(r)}">${esc(r)}</button>`).join('')}
          </div>
        </div>
      ` : ''}
      <div class="form-group">
        <label class="form-label">Заметки</label>
        <textarea id="mNotes" class="form-textarea" rows="2" placeholder="Дополнительно...">${esc(task ? (task.notes || '') : '')}</textarea>
      </div>
      <div class="form-row">
        <div class="form-group">
          <label class="form-label">Предмет</label>
          <select id="mCat" class="form-select">
            ${editableCats.map(c => `<option value="${esc(c.id)}" ${c.id === defaultCatId ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}
          </select>
        </div>
        <div class="form-group">
          <label class="form-label">Приоритет</label>
          <select id="mPriority" class="form-select">
            ${['Низкий', 'Обычный', 'Срочный'].map(p => `<option value="${p}" ${(task?.priority || 'Обычный') === p ? 'selected' : ''}>${p}</option>`).join('')}
          </select>
        </div>
      </div>
      <div class="form-group" style="display:flex;align-items:center;gap:8px;">
        <input type="checkbox" id="mUnscheduled" ${isUnscheduled ? 'checked' : ''} />
        <label for="mUnscheduled" style="font-size:13px;font-weight:600;">Без даты (положить в «Без даты»)</label>
      </div>
      <div id="mDateBlock" style="${isUnscheduled ? 'display:none;' : ''}">
        <div class="form-row">
          <div class="form-group">
            <label class="form-label">Дата</label>
            <input type="date" id="mDate" class="form-input" value="${dateToLocalInput(baseDate)}" />
          </div>
          <div class="form-group">
            <label class="form-label">Время</label>
            <input type="time" id="mTime" class="form-input" value="${formatTime(baseDate)}" />
          </div>
        </div>
        <div class="form-group" style="display:flex;align-items:center;gap:8px;">
          <input type="checkbox" id="mWeekly" ${isWeekly ? 'checked' : ''} />
          <label for="mWeekly" style="font-size:13px;font-weight:600;">🔁 Повторять каждую неделю</label>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Подзадачи (каждая с новой строки)</label>
        <textarea id="mSubtasks" class="form-textarea" rows="2" placeholder="Пункт 1&#10;Пункт 2">${esc((task?.subtasks || []).map(s => s.title).join('\n'))}</textarea>
      </div>
      <div style="display:flex;gap:8px;justify-content:flex-end;margin-top:14px;">
        <button class="btn btn-ghost" id="mCancel">Отмена</button>
        <button class="btn btn-primary" id="mSave">${isEdit ? 'Сохранить' : 'Добавить'}</button>
      </div>
    `);

    document.getElementById('mClose').onclick = closeModal;
    document.getElementById('mCancel').onclick = closeModal;
    document.getElementById('mUnscheduled').onchange = (e) => {
      document.getElementById('mDateBlock').style.display = e.target.checked ? 'none' : 'block';
    };
    document.querySelectorAll('[data-qf]').forEach(btn => {
      btn.onclick = () => { document.getElementById('mTitle').value = btn.dataset.qf; };
    });
    const mCat = document.getElementById('mCat');
    if (mCat && !isEdit) {
      mCat.onchange = () => {
        const list = recentTitlesForCategory(mCat.value);
        const wrap = document.getElementById('quickFillChips');
        if (wrap) {
          wrap.innerHTML = `<button type="button" class="pill" data-qf="Занятие">Занятие</button>` +
            list.map(r => `<button type="button" class="pill" data-qf="${esc(r)}">${esc(r)}</button>`).join('');
          wrap.querySelectorAll('[data-qf]').forEach(btn => {
            btn.onclick = () => { document.getElementById('mTitle').value = btn.dataset.qf; };
          });
        }
      };
    }

    document.getElementById('mSave').onclick = () => {
      const title = document.getElementById('mTitle').value.trim();
      if (!title) return showToast('Введи название задачи');
      const notes = document.getElementById('mNotes').value.trim();
      const catId = document.getElementById('mCat').value;
      const priority = document.getElementById('mPriority').value;
      const unsched = document.getElementById('mUnscheduled').checked;
      const dStr = document.getElementById('mDate').value;
      const tStr = document.getElementById('mTime').value || '12:00';
      const due = new Date(`${dStr}T${tStr}:00`);
      const validDue = isNaN(due.getTime()) ? new Date() : due;
      const weekly = !unsched && document.getElementById('mWeekly').checked;
      const subLines = document.getElementById('mSubtasks').value.split('\n').map(s => s.trim()).filter(Boolean);

      if (isEdit) {
        task.title = title;
        task.notes = notes;
        task.categoryId = catId;
        task.priority = priority;
        task.isUnscheduled = unsched;
        task.dueDate = validDue.toISOString();
        task.recurrence = weekly ? 'Каждую неделю' : 'Без повтора';
        const oldMap = new Map((task.subtasks || []).map(s => [s.title, s]));
        task.subtasks = subLines.map(line => oldMap.get(line) || { id: uuid(), title: line, isCompleted: false });
      } else {
        state.tasks.push({
          id: uuid(),
          title,
          notes,
          dueDate: validDue.toISOString(),
          isCompleted: false,
          priority,
          createdAt: new Date().toISOString(),
          hasReminder: false,
          reminderDate: null,
          recurrence: weekly ? 'Каждую неделю' : 'Без повтора',
          categoryId: catId,
          subtasks: subLines.map(line => ({ id: uuid(), title: line, isCompleted: false })),
          isUnscheduled: unsched
        });
      }
      saveState(true);
      closeModal();
      render();
    };
  }

  function openDayDetailModal(dateKeyStr) {
    const [y, m, d] = dateKeyStr.split('-').map(Number);
    const date = new Date(y, m - 1, d);
    const mark = getHighlightForDate(date);
    const dayTasks = getTasksForDate(date, ui.selectedCategoryId);
    const courses = getCourseBlocksForDate(date);
    let chosenHex = mark ? mark.colorHex : '#EF4444';

    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">${formatRuDate(date, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })}</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>

      <div class="card" style="background:var(--bg);margin-bottom:14px;">
        <div style="font-weight:700;font-size:13px;margin-bottom:8px;">🎨 Выделить день цветом / событие</div>
        <div class="form-group">
          <input type="text" id="mMarkTitle" class="form-input" placeholder="Например: Новый год" value="${esc(mark ? mark.title : '')}" />
        </div>
        <div class="color-swatches" style="margin-bottom:10px;">
          ${PRESET_COLORS.map(hex => `<button type="button" class="swatch ${chosenHex.toUpperCase() === hex ? 'active' : ''}" data-mcolor="${hex}" style="background:${hex};"></button>`).join('')}
          <input type="color" id="mMarkPicker" value="${esc(chosenHex)}" />
        </div>
        <div style="display:flex;gap:8px;">
          <button class="btn btn-primary btn-sm" id="mSaveMark">Сохранить событие</button>
          ${mark ? `<button class="btn btn-danger btn-sm" id="mClearMark">Убрать</button>` : ''}
        </div>
      </div>

      ${courses.length > 0 ? `
        <div style="margin-bottom:12px;">
          <div style="font-size:12px;font-weight:700;color:var(--text-sec);margin-bottom:6px;">🕒 Занятия по расписанию:</div>
          ${courses.map(b => {
            const c = getCategory(b.categoryId);
            return `<div style="font-size:13px;margin-bottom:4px;"><strong style="color:${esc(c.colorHex)};">${pad(b.startHour)}:${pad(b.startMinute)}–${pad(b.endHour)}:${pad(b.endMinute)}</strong> ${esc(b.title)}</div>`;
          }).join('')}
        </div>
      ` : ''}

      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
        <strong>Задачи дня (${dayTasks.length})</strong>
        <div style="display:flex;gap:6px;">
          ${dayTasks.length > 0 ? `<button class="btn btn-ghost btn-sm" id="mDayCopy">📋 Копировать</button>` : ''}
          <button class="btn btn-primary btn-sm" id="mDayAdd">+ Задача</button>
        </div>
      </div>

      <div class="task-list">
        ${dayTasks.length === 0
          ? `<div style="text-align:center;color:var(--text-sec);padding:18px;font-size:13px;">Задач на этот день нет</div>`
          : dayTasks.map(t => renderTaskCard(t, true)).join('')}
      </div>
    `);

    document.getElementById('mClose').onclick = closeModal;
    document.querySelectorAll('[data-mcolor]').forEach(btn => {
      btn.onclick = () => {
        chosenHex = btn.dataset.mcolor;
        document.getElementById('mMarkPicker').value = chosenHex;
        document.querySelectorAll('[data-mcolor]').forEach(x => x.classList.remove('active'));
        btn.classList.add('active');
      };
    });
    document.getElementById('mMarkPicker').oninput = (e) => { chosenHex = e.target.value; };
    document.getElementById('mSaveMark').onclick = () => {
      const t = document.getElementById('mMarkTitle').value.trim();
      setHighlightForDate(date, t, chosenHex);
      openDayDetailModal(dateKeyStr);
    };
    const clearBtn = document.getElementById('mClearMark');
    if (clearBtn) {
      clearBtn.onclick = () => {
        setHighlightForDate(date, '', chosenHex);
        openDayDetailModal(dateKeyStr);
      };
    }
    document.getElementById('mDayAdd').onclick = () => openTaskModal(null, date, false);
    const copyBtn = document.getElementById('mDayCopy');
    if (copyBtn) copyBtn.onclick = () => openCopyModal(date);

    // Bind task card clicks inside modal
    bindTaskCardButtons(document.getElementById('modalCard'), () => openDayDetailModal(dateKeyStr));
  }

  function openCopyModal(sourceDate) {
    const tmrw = new Date(sourceDate);
    tmrw.setDate(tmrw.getDate() + 1);
    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">Копирование расписания</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>
      <div class="form-group">
        <label class="form-label">Скопировать задачи из ${formatRuDate(sourceDate, { day: 'numeric', month: 'long' })} на дату:</label>
        <input type="date" id="mCopyTarget" class="form-input" value="${dateToLocalInput(tmrw)}" />
      </div>
      <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:12px;">
        <button class="btn btn-primary" id="mCopyDayBtn">Скопировать задачи дня</button>
        <button class="btn btn-soft" id="mCopyWeekBtn">Повторить всю неделю (+7 дней)</button>
      </div>
    `);
    document.getElementById('mClose').onclick = closeModal;
    document.getElementById('mCopyDayBtn').onclick = () => {
      const targetStr = document.getElementById('mCopyTarget').value;
      const targetDate = new Date(`${targetStr}T12:00:00`);
      const src = getTasksForDate(sourceDate);
      let count = 0;
      src.forEach(item => {
        const old = new Date(item.dueDate);
        const dt = new Date(targetDate);
        dt.setHours(old.getHours(), old.getMinutes(), 0, 0);
        state.tasks.push({
          ...item,
          id: uuid(),
          dueDate: dt.toISOString(),
          isCompleted: false,
          createdAt: new Date().toISOString(),
          subtasks: (item.subtasks || []).map(s => ({ id: uuid(), title: s.title, isCompleted: false }))
        });
        count++;
      });
      saveState(true);
      closeModal();
      render();
      showToast(`Скопировано задач: ${count}`);
    };
    document.getElementById('mCopyWeekBtn').onclick = () => {
      const days = getWeekDays(sourceDate);
      let count = 0;
      days.forEach(d => {
        const target = new Date(d);
        target.setDate(d.getDate() + 7);
        getTasksForDate(d).forEach(item => {
          const old = new Date(item.dueDate);
          const dt = new Date(target);
          dt.setHours(old.getHours(), old.getMinutes(), 0, 0);
          state.tasks.push({
            ...item,
            id: uuid(),
            dueDate: dt.toISOString(),
            isCompleted: false,
            createdAt: new Date().toISOString(),
            subtasks: (item.subtasks || []).map(s => ({ id: uuid(), title: s.title, isCompleted: false }))
          });
          count++;
        });
      });
      saveState(true);
      closeModal();
      render();
      showToast(`Скопировано на следующую неделю: ${count}`);
    };
  }

  function openScheduleDateModal(taskId) {
    const tmrw = new Date();
    tmrw.setDate(tmrw.getDate() + 1);
    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">Назначить дату</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>
      <div style="display:flex;gap:8px;margin-bottom:12px;">
        <button class="btn btn-soft" id="mQuickToday">Сегодня</button>
        <button class="btn btn-soft" id="mQuickTomorrow">Завтра</button>
      </div>
      <div class="form-group">
        <label class="form-label">Или выбрать день:</label>
        <input type="date" id="mSchedDate" class="form-input" value="${dateToLocalInput(new Date())}" />
      </div>
      <button class="btn btn-primary" id="mSchedSave">Назначить</button>
    `);
    document.getElementById('mClose').onclick = closeModal;
    document.getElementById('mQuickToday').onclick = () => { scheduleBacklogTask(taskId, new Date()); closeModal(); };
    document.getElementById('mQuickTomorrow').onclick = () => { scheduleBacklogTask(taskId, tmrw); closeModal(); };
    document.getElementById('mSchedSave').onclick = () => {
      const val = document.getElementById('mSchedDate').value;
      scheduleBacklogTask(taskId, new Date(`${val}T12:00:00`));
      closeModal();
    };
  }

  function openCourseModal(editingId = null, defaultWeekday = 2) {
    const block = editingId ? state.courseBlocks.find(b => b.id === editingId) : null;
    const isEdit = !!block;
    const editableCats = state.categories.filter(c => c.id !== 'all');
    const sTime = block ? `${pad(block.startHour)}:${pad(block.startMinute)}` : '16:00';
    const eTime = block ? `${pad(block.endHour)}:${pad(block.endMinute)}` : '17:30';

    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">${isEdit ? 'Редактировать занятие' : 'Новое занятие'}</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>
      <div class="form-group">
        <label class="form-label">Название</label>
        <input type="text" id="cTitle" class="form-input" placeholder="Курсы обществознания" value="${esc(block ? block.title : '')}" />
      </div>
      <div class="form-row">
        <div class="form-group">
          <label class="form-label">День недели</label>
          <select id="cWeekday" class="form-select">
            ${WEEKDAYS_ORDERED.map(w => `<option value="${w.id}" ${(block ? block.weekday : defaultWeekday) === w.id ? 'selected' : ''}>${w.full}</option>`).join('')}
          </select>
        </div>
        <div class="form-group">
          <label class="form-label">Предмет</label>
          <select id="cCat" class="form-select">
            ${editableCats.map(c => `<option value="${esc(c.id)}" ${(block?.categoryId || editableCats[0]?.id) === c.id ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}
          </select>
        </div>
      </div>
      <div class="form-row">
        <div class="form-group">
          <label class="form-label">Начало</label>
          <input type="time" id="cStart" class="form-input" value="${sTime}" />
        </div>
        <div class="form-group">
          <label class="form-label">Окончание</label>
          <input type="time" id="cEnd" class="form-input" value="${eTime}" />
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Место / Ссылка (опционально)</label>
        <input type="text" id="cLoc" class="form-input" placeholder="Каб. 204 или Zoom" value="${esc(block ? (block.location || '') : '')}" />
      </div>
      <div style="display:flex;gap:8px;justify-content:flex-end;">
        <button class="btn btn-ghost" id="mCancel">Отмена</button>
        <button class="btn btn-primary" id="cSave">${isEdit ? 'Сохранить' : 'Добавить'}</button>
      </div>
    `);
    document.getElementById('mClose').onclick = closeModal;
    document.getElementById('mCancel').onclick = closeModal;
    document.getElementById('cSave').onclick = () => {
      const title = document.getElementById('cTitle').value.trim();
      if (!title) return showToast('Введи название занятия');
      const weekday = Number(document.getElementById('cWeekday').value);
      const categoryId = document.getElementById('cCat').value;
      const [sh, sm] = (document.getElementById('cStart').value || '16:00').split(':').map(Number);
      const [eh, em] = (document.getElementById('cEnd').value || '17:30').split(':').map(Number);
      const location = document.getElementById('cLoc').value.trim();
      if (isEdit) {
        Object.assign(block, { title, weekday, categoryId, startHour: sh, startMinute: sm, endHour: eh, endMinute: em, location });
      } else {
        state.courseBlocks.push({ id: uuid(), title, weekday, categoryId, startHour: sh, startMinute: sm, endHour: eh, endMinute: em, location });
      }
      saveState(true);
      closeModal();
      render();
    };
  }

  function openCategoryModal(editingId = null) {
    const cat = editingId ? state.categories.find(c => c.id === editingId) : null;
    const isEdit = !!cat;
    let chosenColor = cat ? cat.colorHex : '#3B82F6';

    openModal(`
      <div class="modal-header">
        <h2 class="modal-title">${isEdit ? 'Изменить предмет' : 'Новый предмет'}</h2>
        <button class="btn btn-ghost btn-sm" id="mClose">✕</button>
      </div>
      <div class="form-group">
        <label class="form-label">Название предмета</label>
        <input type="text" id="catName" class="form-input" placeholder="Английский язык" value="${esc(cat ? cat.name : '')}" />
      </div>
      <div class="form-group">
        <label class="form-label">Цвет</label>
        <div class="color-swatches">
          ${PRESET_COLORS.map(hex => `<button type="button" class="swatch ${chosenColor.toUpperCase() === hex ? 'active' : ''}" data-ccol="${hex}" style="background:${hex};"></button>`).join('')}
          <input type="color" id="catPicker" value="${esc(chosenColor)}" />
        </div>
      </div>
      <div style="display:flex;gap:8px;justify-content:flex-end;margin-top:14px;">
        <button class="btn btn-ghost" id="mCancel">Отмена</button>
        <button class="btn btn-primary" id="catSave">${isEdit ? 'Сохранить' : 'Добавить'}</button>
      </div>
    `);
    document.getElementById('mClose').onclick = closeModal;
    document.getElementById('mCancel').onclick = closeModal;
    document.querySelectorAll('[data-ccol]').forEach(btn => {
      btn.onclick = () => {
        chosenColor = btn.dataset.ccol;
        document.getElementById('catPicker').value = chosenColor;
        document.querySelectorAll('[data-ccol]').forEach(x => x.classList.remove('active'));
        btn.classList.add('active');
      };
    });
    document.getElementById('catPicker').oninput = (e) => { chosenColor = e.target.value; };
    document.getElementById('catSave').onclick = () => {
      const name = document.getElementById('catName').value.trim();
      if (!name) return showToast('Введи название');
      if (isEdit) {
        cat.name = name;
        cat.colorHex = chosenColor;
      } else {
        state.categories.push({ id: 'cat_' + uuid().slice(0, 8), name, icon: 'book.fill', colorHex: chosenColor });
      }
      saveState(true);
      closeModal();
      render();
    };
  }

  // ---------------- Event Binding ----------------
  function bindTaskCardButtons(root, onAfterSubAction = null) {
    root.querySelectorAll('[data-toggle-task]').forEach(btn => {
      btn.onclick = () => { toggleTaskCompletion(btn.dataset.toggleTask); if (onAfterSubAction) onAfterSubAction(); };
    });
    root.querySelectorAll('[data-toggle-sub]').forEach(el => {
      el.onclick = () => {
        const [tid, sid] = el.dataset.toggleSub.split('|');
        toggleSubtask(tid, sid);
        if (onAfterSubAction) onAfterSubAction();
      };
    });
    root.querySelectorAll('[data-edit-task]').forEach(btn => {
      btn.onclick = () => openTaskModal(btn.dataset.editTask);
    });
    root.querySelectorAll('[data-delete-task]').forEach(btn => {
      btn.onclick = () => { deleteTask(btn.dataset.deleteTask); if (onAfterSubAction) onAfterSubAction(); };
    });
    root.querySelectorAll('[data-to-backlog]').forEach(btn => {
      btn.onclick = () => { moveTaskToBacklog(btn.dataset.toBacklog); if (onAfterSubAction) onAfterSubAction(); };
    });
    root.querySelectorAll('[data-schedule-task]').forEach(btn => {
      btn.onclick = () => openScheduleDateModal(btn.dataset.scheduleTask);
    });
  }

  function bindDynamicEvents() {
    const mc = document.getElementById('mainContent');
    bindTaskCardButtons(mc);

    mc.querySelectorAll('[data-cat]').forEach(btn => {
      btn.onclick = () => { ui.selectedCategoryId = btn.dataset.cat; render(); };
    });

    mc.querySelectorAll('[data-filter]').forEach(btn => {
      btn.onclick = () => { ui.filterStatus = btn.dataset.filter; render(); };
    });

    mc.querySelectorAll('[data-pick-date]').forEach(btn => {
      btn.onclick = () => {
        const [y, m, d] = btn.dataset.pickDate.split('-').map(Number);
        ui.selectedDate = new Date(y, m - 1, d);
        render();
      };
    });

    mc.querySelectorAll('[data-open-day]').forEach(el => {
      el.onclick = () => openDayDetailModal(el.dataset.openDay);
    });

    const sInput = document.getElementById('searchInput');
    if (sInput) {
      sInput.oninput = (e) => {
        ui.searchQuery = e.target.value;
        const pos = sInput.selectionStart;
        render();
        const ni = document.getElementById('searchInput');
        if (ni) { ni.focus(); ni.setSelectionRange(pos, pos); }
      };
    }

    const bind = (id, fn) => { const el = document.getElementById(id); if (el) el.onclick = fn; };
    bind('btnRollover', rolloverOverdue);
    bind('btnAddDayTask', () => openTaskModal(null, ui.selectedDate, false));
    bind('btnCopySchedule', () => openCopyModal(ui.selectedDate));
    bind('btnPrevWeek', () => { ui.selectedDate.setDate(ui.selectedDate.getDate() - 7); render(); });
    bind('btnNextWeek', () => { ui.selectedDate.setDate(ui.selectedDate.getDate() + 7); render(); });
    bind('btnTodayWeek', () => { ui.selectedDate = new Date(); render(); });

    bind('btnPrevMonth', () => { ui.currentMonth = new Date(ui.currentMonth.getFullYear(), ui.currentMonth.getMonth() - 1, 1); render(); });
    bind('btnNextMonth', () => { ui.currentMonth = new Date(ui.currentMonth.getFullYear(), ui.currentMonth.getMonth() + 1, 1); render(); });
    bind('btnTodayMonth', () => { ui.currentMonth = new Date(); render(); });
    bind('btnPrintMonth', () => window.print());

    bind('btnAddBacklog', () => openTaskModal(null, new Date(), true));
    bind('btnAddCourse', () => openCourseModal(null, toSwiftWeekday(new Date())));
    mc.querySelectorAll('[data-add-course-day]').forEach(btn => {
      btn.onclick = () => openCourseModal(null, Number(btn.dataset.addCourseDay));
    });
    mc.querySelectorAll('[data-edit-course]').forEach(btn => {
      btn.onclick = () => openCourseModal(btn.dataset.editCourse);
    });
    mc.querySelectorAll('[data-del-course]').forEach(btn => {
      btn.onclick = () => {
        state.courseBlocks = state.courseBlocks.filter(b => b.id !== btn.dataset.delCourse);
        saveState(true);
        render();
      };
    });

    mc.querySelectorAll('[data-heat-info]').forEach(cell => {
      cell.onclick = () => {
        ui.selectedHeatmapDay = cell.dataset.heatInfo;
        const txt = document.getElementById('heatmapSelectionText');
        if (txt) txt.textContent = ui.selectedHeatmapDay;
      };
    });

    // Settings handlers
    bind('btnGenCode', () => {
      const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
      const p = () => Array.from({ length: 4 }, () => chars[Math.floor(Math.random() * chars.length)]).join('');
      const inp = document.getElementById('cfgSyncCode');
      if (inp) inp.value = `plan-${p()}-${p()}`;
    });
    bind('btnSaveCloud', () => {
      config.firebaseURL = document.getElementById('cfgDbUrl').value.trim();
      config.syncCode = document.getElementById('cfgSyncCode').value.trim();
      config.autoSync = document.getElementById('cfgAutoSync').checked;
      saveConfig();
      syncWithCloud(false);
    });
    bind('btnForcePush', () => {
      config.firebaseURL = document.getElementById('cfgDbUrl').value.trim();
      config.syncCode = document.getElementById('cfgSyncCode').value.trim();
      saveConfig();
      pushToCloud(false);
    });
    bind('btnForcePull', () => {
      config.firebaseURL = document.getElementById('cfgDbUrl').value.trim();
      config.syncCode = document.getElementById('cfgSyncCode').value.trim();
      saveConfig();
      forcePullFromCloud();
    });
    bind('btnCopyPcLink', () => {
      const link = `${window.location.origin}${window.location.pathname}?db=${encodeURIComponent(normalizeDbUrl(config.firebaseURL))}&code=${encodeURIComponent(sanitizeCode(config.syncCode))}`;
      navigator.clipboard.writeText(link).then(() => showToast('Ссылка скопирована!'));
    });

    bind('btnAddCategory', () => openCategoryModal(null));
    mc.querySelectorAll('[data-edit-cat]').forEach(btn => {
      btn.onclick = () => openCategoryModal(btn.dataset.editCat);
    });
    mc.querySelectorAll('[data-del-cat]').forEach(btn => {
      btn.onclick = () => {
        const id = btn.dataset.delCat;
        const remaining = state.categories.filter(c => c.id !== 'all' && c.id !== id);
        if (!remaining.length) return;
        const fallback = remaining[0].id;
        state.tasks.forEach(t => { if (t.categoryId === id) t.categoryId = fallback; });
        state.courseBlocks.forEach(b => { if (b.categoryId === id) b.categoryId = fallback; });
        state.categories = state.categories.filter(c => c.id !== id);
        saveState(true);
        render();
      };
    });

    mc.querySelectorAll('[data-pick-theme]').forEach(btn => {
      btn.onclick = () => {
        config.accentHex = btn.dataset.pickTheme;
        saveConfig();
        applyTheme();
        render();
      };
    });
    const picker = document.getElementById('customThemeColor');
    if (picker) {
      picker.oninput = (e) => {
        config.accentHex = e.target.value;
        saveConfig();
        applyTheme();
      };
    }
    bind('btnThemeModeSettings', () => {
      config.darkTheme = !config.darkTheme;
      saveConfig();
      applyTheme();
      render();
    });
  }

  // ---------------- Boot ----------------
  loadLocal();

  document.querySelectorAll('.nav-item, .mnav-item').forEach(btn => {
    btn.onclick = () => { ui.tab = btn.dataset.tab; render(); };
  });

  document.getElementById('btnGlobalAdd').onclick = () => openTaskModal(null, ui.selectedDate, ui.tab === 'backlog');
  document.getElementById('btnMobileAdd').onclick = () => openTaskModal(null, ui.selectedDate, ui.tab === 'backlog');
  document.getElementById('btnSyncNow').onclick = () => syncWithCloud(false);
  document.getElementById('btnMobileSync').onclick = () => syncWithCloud(false);
  document.getElementById('btnToggleTheme').onclick = () => {
    config.darkTheme = !config.darkTheme;
    saveConfig();
    applyTheme();
    if (ui.tab === 'settings') render();
  };

  document.getElementById('modalBackdrop').onclick = (e) => {
    if (e.target.id === 'modalBackdrop') closeModal();
  };

  render();

  if (isCloudConfigured()) {
    setSyncUI('syncing', 'Подключение...');
    syncWithCloud(true);
  } else {
    setSyncUI('idle', 'Локальный режим');
  }

  // Background auto-sync every 8 seconds and on window focus
  setInterval(() => {
    if (config.autoSync && isCloudConfigured() && document.visibilityState === 'visible') {
      syncWithCloud(true);
    }
  }, 8000);

  window.addEventListener('focus', () => {
    if (config.autoSync && isCloudConfigured()) syncWithCloud(true);
  });

  if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }
})();
