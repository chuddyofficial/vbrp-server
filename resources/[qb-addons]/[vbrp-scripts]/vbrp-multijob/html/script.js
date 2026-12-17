(function () {
    const appEl = document.getElementById('app');
    const panelEl = document.getElementById('panel');
    const listEl = document.getElementById('jobList');
    const dutyBtn = document.getElementById('dutyBtn');
    const dutyBox = document.getElementById('dutyBox');
    const confirmEl = document.getElementById('confirm');

    let pendingRemove = null;
    let data = null;

    const TYPE_LABELS = { leo: 'Law enforcement', ems: 'Medical', fire: 'Fire', mechanic: 'Mechanic', doj: 'Justice' };

    function post(name, body) {
        return fetch('https://' + GetParentResourceName() + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {}),
        }).catch(function () {});
    }

    // Everything coming from the game goes in through textContent, never innerHTML.
    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = text;
        return node;
    }
    function icon(name) { const i = el('i', 'fa-solid ' + (name || 'fa-briefcase')); return i; }
    function chip(text, cls) { return el('span', 'chip' + (cls ? ' ' + cls : ''), text); }
    function money(n) { return '$' + Math.round(n || 0).toLocaleString('en-US'); }
    function hours(sec) {
        sec = Number(sec) || 0;
        if (sec < 60) return '0 h';
        const h = sec / 3600;
        return (h < 10 ? h.toFixed(1) : Math.round(h)) + ' h';
    }
    function ago(ts) {
        if (!ts) return 'never used';
        const d = Math.floor(Date.now() / 1000) - ts;
        if (d < 120) return 'used just now';
        if (d < 3600) return 'used ' + Math.floor(d / 60) + ' min ago';
        if (d < 86400) return 'used ' + Math.floor(d / 3600) + ' h ago';
        return 'used ' + Math.floor(d / 86400) + ' d ago';
    }
    function accent(node, color) { if (color) node.style.setProperty('--c', color); }

    function renderHero(cur) {
        const hero = document.getElementById('hero');
        const avatar = document.getElementById('heroAvatar');
        hero.style.setProperty('--hero', cur.color || '#3fa6ff');
        avatar.textContent = '';
        avatar.appendChild(icon(cur.isDefault ? 'fa-user' : cur.icon));
        document.getElementById('heroName').textContent = cur.isDefault ? (cur.label || 'Unemployed') : cur.label;

        const chips = document.getElementById('heroChips');
        chips.textContent = '';
        if (!cur.isDefault) {
            if (cur.gradeName) chips.appendChild(chip(cur.gradeName));
            chips.appendChild(chip(money(cur.payment) + ' per paycheck'));
            if (cur.isboss) chips.appendChild(chip('Boss', 'warn'));
            if (cur.type && TYPE_LABELS[cur.type]) chips.appendChild(chip(TYPE_LABELS[cur.type]));
        } else {
            chips.appendChild(chip('No active job'));
        }

        const noDuty = cur.isDefault || data.dutyDisabled;
        dutyBox.classList.toggle('on', !noDuty && cur.onduty);
        dutyBtn.disabled = noDuty;
        dutyBtn.setAttribute('aria-checked', !noDuty && cur.onduty ? 'true' : 'false');
        document.getElementById('dutyLabel').textContent = cur.isDefault ? 'No duty status' : (data.dutyDisabled ? 'Duty switch disabled' : (cur.onduty ? 'On duty' : 'Off duty'));
    }

    function jobCard(job, cur) {
        const card = el('div', 'job' + (job.current ? ' current' : ''));
        accent(card, job.color);
        const ico = el('div', 'job-ico'); ico.appendChild(icon(job.icon)); card.appendChild(ico);

        const main = el('div', 'job-main');
        const name = el('div', 'job-name');
        name.appendChild(document.createTextNode(job.label));
        if (job.pinned) { const s = icon('fa-star'); s.classList.add('star'); name.appendChild(s); }
        if (job.current) name.appendChild(el('span', 'badge-cur', cur.onduty ? 'CURRENT - ON DUTY' : 'CURRENT'));
        main.appendChild(name);
        main.appendChild(el('div', 'job-sub', job.blurb || ''));

        const chips = el('div', 'job-chips');
        chips.appendChild(chip(job.gradeName || 'Rank ' + job.grade));
        chips.appendChild(chip(money(job.payment) + ' / paycheck'));
        if (job.isboss) chips.appendChild(chip('Boss', 'warn'));
        if (data.trackTime) chips.appendChild(chip(hours(job.seconds) + ' on duty'));
        chips.appendChild(chip(ago(job.lastUsed)));
        main.appendChild(chips);

        if (job.grades > 1) {
            const bar = el('div', 'rank-bar'); const fill = el('i');
            fill.style.width = Math.round(((job.grade + 1) / job.grades) * 100) + '%';
            bar.appendChild(fill); bar.title = 'Rank ' + (job.grade + 1) + ' of ' + job.grades;
            main.appendChild(bar);
        }
        if (job.blocked) main.appendChild(el('div', 'lock-note', job.blocked));
        card.appendChild(main);

        const act = el('div', 'job-actions');
        if (!job.current) {
            const go = el('button', 'btn btn-primary', data.dutyDisabled ? 'Switch' : 'Switch and go on duty');
            go.disabled = !!job.blocked;
            go.addEventListener('click', function () { post('switchJob', { job: job.name, duty: !data.dutyDisabled }); });
            act.appendChild(go);
            const only = el('button', 'btn mini'); only.title = 'Switch without going on duty'; only.appendChild(icon('fa-arrow-right-arrow-left'));
            only.disabled = !!job.blocked || data.dutyDisabled;
            if (!data.dutyDisabled) only.addEventListener('click', function () { post('switchJob', { job: job.name, duty: false }); });
            else only.classList.add('hidden');
            act.appendChild(only);
        }
        const pin = el('button', 'btn mini' + (job.pinned ? ' on' : '')); pin.title = job.pinned ? 'Remove favourite' : 'Make favourite (listed first)'; pin.appendChild(icon('fa-star'));
        pin.addEventListener('click', function () { post('pinJob', { job: job.name }); });
        act.appendChild(pin);
        if (!job.current) {
            const rm = el('button', 'btn mini'); rm.title = 'Remove from my list'; rm.appendChild(icon('fa-trash'));
            rm.addEventListener('click', function () { askRemove(job); });
            act.appendChild(rm);
        }
        card.appendChild(act);
        return card;
    }

    function render(d) {
        data = d;
        const cur = d.current || {};
        renderHero(cur);

        // slots
        const used = d.jobs.length, max = d.max || 3;
        const pips = document.getElementById('pips'); pips.textContent = '';
        for (let i = 0; i < max; i++) pips.appendChild(el('span', 'pip' + (i < used ? ' on' : '')));
        document.getElementById('slotsText').textContent = used + ' of ' + max + ' slots used';

        listEl.textContent = '';
        // the "no job" fallback
        if (d.fallback) {
            const card = el('div', 'job');
            const ico = el('div', 'job-ico'); ico.appendChild(icon('fa-user')); card.appendChild(ico);
            const main = el('div', 'job-main');
            main.appendChild(el('div', 'job-name', d.fallback.label));
            main.appendChild(el('div', 'job-sub', 'Leave your current job without quitting it'));
            if (d.fallback.blocked) main.appendChild(el('div', 'lock-note', d.fallback.blocked));
            card.appendChild(main);
            const act = el('div', 'job-actions');
            const b = el('button', 'btn', 'Switch'); b.disabled = !!d.fallback.blocked;
            b.addEventListener('click', function () { post('switchJob', { job: d.fallback.name, duty: false }); });
            act.appendChild(b); card.appendChild(act);
            listEl.appendChild(card);
        }
        d.jobs.forEach(function (j) { listEl.appendChild(jobCard(j, cur)); });
        for (let i = used; i < max; i++) {
            const slot = el('div', 'empty-slot'); slot.appendChild(icon('fa-circle-plus'));
            slot.appendChild(el('span', '', 'Free slot. Get hired anywhere and the job saves here automatically.'));
            listEl.appendChild(slot);
        }
        document.getElementById('hint').textContent = d.jobs.length > 1 ? 'Number keys 1-' + Math.min(9, d.jobs.length) + ' switch to a job' : '';
    }

    function askRemove(job) {
        pendingRemove = job.name;
        document.getElementById('confirmText').textContent = 'Remove ' + job.label + ' from your list? You will have to be hired again to get it back, and you keep none of its rank.';
        confirmEl.classList.remove('hidden');
    }
    document.getElementById('confirmNo').addEventListener('click', function () { pendingRemove = null; confirmEl.classList.add('hidden'); });
    document.getElementById('confirmYes').addEventListener('click', function () {
        if (pendingRemove) post('removeJob', { job: pendingRemove });
        pendingRemove = null; confirmEl.classList.add('hidden');
    });

    dutyBtn.addEventListener('click', function () { if (!dutyBtn.disabled) post('toggleDuty'); });
    document.getElementById('closeBtn').addEventListener('click', function () { post('close'); });

    window.addEventListener('keydown', function (e) {
        if (appEl.classList.contains('hidden')) return;
        if (e.key === 'Escape') {
            if (!confirmEl.classList.contains('hidden')) { confirmEl.classList.add('hidden'); pendingRemove = null; return; }
            post('close'); return;
        }
        if (/^[1-9]$/.test(e.key) && data && confirmEl.classList.contains('hidden')) {
            const job = data.jobs[Number(e.key) - 1];
            if (job && !job.current && !job.blocked) post('switchJob', { job: job.name, duty: !data.dutyDisabled });
        }
    });

    window.addEventListener('message', function (ev) {
        const m = ev.data || {};
        if (m.action === 'open') { render(m); appEl.classList.remove('hidden'); }
        else if (m.action === 'update') { render(m); }
        else if (m.action === 'close') { appEl.classList.add('hidden'); confirmEl.classList.add('hidden'); pendingRemove = null; }
    });
})();
