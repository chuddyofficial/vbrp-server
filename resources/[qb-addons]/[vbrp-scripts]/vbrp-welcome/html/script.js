(() => {
'use strict';

const RES = 'vbrp-welcome';
const $ = (id) => document.getElementById(id);
const post = (name, body) => fetch(`https://${RES}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(body || {}),
}).catch(() => {});

const CIRC = 2 * Math.PI * 19; // timer ring length

const TITLES = {
    welcome: 'Welcome',
    character: 'Your character',
    start: 'Getting started',
    controls: 'Controls',
    rules: 'City rules',
    updates: 'What is new',
    ready: 'Ready',
};

const S = { pages: [], i: 0, data: null, cfg: null, optOut: false, left: 0, total: 0, paused: false, timer: null, dir: 1 };

const money = (n) => '$' + Math.round(Number(n) || 0).toLocaleString('en-US');

function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
}

function chip(parent, text, cls) { parent.appendChild(el('span', 'chip ' + (cls || ''), text)); }

/* ------------------------------------------------------------------ pages */

const BUILD = {
    welcome(d, cfg) {
        const p = el('div', 'page');
        const hero = el('div', 'hero');
        const img = el('img', 'wordmark'); img.src = 'img/wordmark.png'; img.alt = cfg.serverName;
        hero.appendChild(img);
        hero.appendChild(el('div', 'hi', d.isNew ? 'Welcome to Vice Beach' : 'Welcome back'));
        hero.appendChild(el('div', 'big', `${d.first} ${d.last}`.trim()));
        hero.appendChild(el('div', 'sub', d.isNew ? 'Your story in the city starts right now.' : (cfg.tagline || '')));
        const chips = el('div', 'chips');
        if (d.isNew) chip(chips, 'New character', 'new');
        else chip(chips, `Login #${d.logins || 1}`, 'cyan');
        if (d.job) chip(chips, d.job + (d.grade ? ' · ' + d.grade : ''), '');
        if (d.gang) chip(chips, d.gang, 'pink');
        hero.appendChild(chips);
        p.appendChild(hero);
        return p;
    },

    character(d) {
        const p = el('div', 'page');
        p.appendChild(el('h2', null, d.isNew ? 'Your new character' : 'Your character'));
        p.appendChild(el('p', 'lead', d.isNew ? 'Everything you start with.' : 'A quick look before you head out.'));
        const wrap = el('div', 'char');
        const side = el('div', 'char-side');
        const initials = ((d.first || '?')[0] + ((d.last || '')[0] || '')).toUpperCase();
        side.appendChild(el('div', 'avatar', initials));
        side.appendChild(el('div', 'char-name', `${d.first} ${d.last}`.trim()));
        const chips = el('div', 'char-chips');
        chip(chips, d.job ? d.job : 'Unemployed', 'cyan');
        if (d.gang) chip(chips, d.gang, 'pink');
        side.appendChild(chips);
        wrap.appendChild(side);

        const main = el('div', 'char-main');
        const money_ = el('div', 'money');
        for (const [label, val] of [['Cash', d.cash], ['Bank', d.bank]]) {
            const b = el('div', 'money-box');
            b.appendChild(el('span', 'label', label));
            b.appendChild(el('b', null, money(val)));
            money_.appendChild(b);
        }
        main.appendChild(money_);
        const facts = el('div', 'facts');
        for (const [label, val] of [['Phone number', d.phone || '-'], ['Citizen ID', d.citizenid || '-'], ['Job', d.job || 'Unemployed'], ['Grade', d.grade || '-']]) {
            const f = el('div', 'fact');
            f.appendChild(el('span', 'label', label));
            f.appendChild(el('b', null, val));
            facts.appendChild(f);
        }
        main.appendChild(facts);
        main.appendChild(el('p', 'note', d.isNew ? 'You can see all of this again on your phone and tablet.' : 'Your phone and tablet always have the latest.'));
        wrap.appendChild(main);
        p.appendChild(wrap);
        return p;
    },

    start(_, cfg) {
        const p = el('div', 'page');
        p.appendChild(el('h2', null, 'Getting started'));
        p.appendChild(el('p', 'lead', 'Five things to do first.'));
        const list = el('div', 'list');
        (cfg.startSteps || []).forEach((s, i) => {
            const it = el('div', 'item'); it.style.animationDelay = (i * 70) + 'ms';
            it.appendChild(el('div', 'n', String(i + 1)));
            const t = el('div');
            t.appendChild(el('h3', null, s.title)); t.appendChild(el('p', null, s.text));
            it.appendChild(t); list.appendChild(it);
        });
        p.appendChild(list);
        return p;
    },

    controls(_, cfg) {
        const p = el('div', 'page');
        p.appendChild(el('h2', null, 'Controls and commands'));
        p.appendChild(el('p', 'lead', 'The ones you will use every day.'));
        const keys = el('div', 'keys');
        (cfg.controls || []).forEach((k, i) => {
            const row = el('div', 'key'); row.style.animationDelay = (i * 50) + 'ms';
            row.appendChild(el('kbd', null, k.key)); row.appendChild(el('span', null, k.text));
            keys.appendChild(row);
        });
        p.appendChild(keys);
        return p;
    },

    rules(_, cfg) {
        const p = el('div', 'page');
        p.appendChild(el('h2', null, 'City rules, short version'));
        p.appendChild(el('p', 'lead', 'The full rules are in our Discord.'));
        const list = el('div', 'list');
        (cfg.rules || []).forEach((s, i) => {
            const it = el('div', 'item'); it.style.animationDelay = (i * 70) + 'ms';
            it.appendChild(el('div', 'n', String(i + 1)));
            const t = el('div');
            t.appendChild(el('h3', null, s.title)); t.appendChild(el('p', null, s.text));
            it.appendChild(t); list.appendChild(it);
        });
        p.appendChild(list);
        return p;
    },

    updates(_, cfg) {
        const p = el('div', 'page');
        p.appendChild(el('h2', null, 'What is new'));
        p.appendChild(el('p', 'lead', 'Latest from the development team.'));
        const ups = el('div', 'ups');
        (cfg.updates || []).slice(0, 3).forEach((u, i) => {
            const b = el('div', 'up'); b.style.animationDelay = (i * 90) + 'ms';
            b.appendChild(el('div', 'v', u.version));
            b.appendChild(el('h3', null, u.title));
            const ul = el('ul');
            (u.lines || []).forEach((l) => ul.appendChild(el('li', null, l)));
            b.appendChild(ul); ups.appendChild(b);
        });
        p.appendChild(ups);
        return p;
    },

    ready(d, cfg) {
        const p = el('div', 'page');
        const r = el('div', 'ready');
        r.appendChild(el('div', hiClass(), d.isNew ? 'You are all set' : 'Have a great session'));
        r.appendChild(el('div', 'big', `${d.first}`.trim() || 'Welcome'));
        r.appendChild(el('p', 'lead', d.isNew ? 'Take your time, make friends and make your story.' : 'See you out there.'));
        const go = el('button', 'btn btn-primary go', 'Enter the city');
        go.type = 'button'; go.addEventListener('click', () => finish());
        r.appendChild(go);
        if (cfg.discord) { const c = el('div', 'chips'); chip(c, 'Discord: ' + cfg.discord, 'cyan'); r.appendChild(c); }
        if (S.optOut) {
            const lab = el('label', 'opt');
            const cb = document.createElement('input'); cb.type = 'checkbox'; cb.id = 'optOut';
            lab.appendChild(cb); lab.appendChild(el('span', null, 'Do not show this again (type /welcome to see it)'));
            r.appendChild(lab);
        }
        p.appendChild(r);
        return p;
    },
};
function hiClass() { return 'hi'; }

/* ------------------------------------------------------------------ navigation */

function render() {
    const id = S.pages[S.i];
    const page = BUILD[id](S.data, S.cfg);
    if (S.dir < 0) page.classList.add('back');
    const body = $('body');
    body.textContent = '';
    body.appendChild(page);
    $('pageKicker').textContent = TITLES[id] || 'Welcome';
    $('btnBack').disabled = S.i === 0;
    const last = S.i === S.pages.length - 1;
    $('btnNext').textContent = last ? 'Enter the city' : 'Next';
    $('btnSkip').hidden = last;
    document.querySelectorAll('.dot').forEach((d, n) => {
        d.classList.toggle('on', n === S.i);
        d.setAttribute('aria-selected', n === S.i ? 'true' : 'false');
    });
}

function go(n) {
    if (n < 0 || n >= S.pages.length || n === S.i) return;
    S.dir = n > S.i ? 1 : -1;
    S.i = n;
    render();
}

function next() { S.i === S.pages.length - 1 ? finish() : go(S.i + 1); }
function back() { go(S.i - 1); }

function buildDots() {
    const dots = $('dots');
    dots.textContent = '';
    S.pages.forEach((id, n) => {
        const b = el('button', 'dot'); b.type = 'button'; b.setAttribute('role', 'tab');
        b.setAttribute('aria-label', TITLES[id] || 'Page ' + (n + 1));
        b.addEventListener('click', () => go(n));
        dots.appendChild(b);
    });
}

/* ------------------------------------------------------------------ countdown */

function paintTimer() {
    $('timerNum').textContent = String(Math.max(0, S.left));
    const done = S.total > 0 ? (S.total - S.left) / S.total : 1;
    $('timerArc').style.strokeDashoffset = String(CIRC * done);
    $('barFill').style.width = (done * 100) + '%';
    $('timer').classList.toggle('paused', S.paused);
    $('btnPause').textContent = S.paused ? 'Resume' : 'Pause';
}

function startTimer() {
    clearInterval(S.timer);
    S.left = S.total = Number(S.cfg.seconds) || 60;
    S.paused = false;
    $('timerArc').style.strokeDasharray = String(CIRC);
    paintTimer();
    S.timer = setInterval(() => {
        if (S.paused) return;
        S.left -= 1;
        paintTimer();
        if (S.left <= 0) finish();
    }, 1000);
}

/* ------------------------------------------------------------------ open / close */

function finish() {
    clearInterval(S.timer);
    const cb = document.getElementById('optOut');
    const optOut = !!(cb && cb.checked);
    $('app').hidden = true;
    post('close', { optOut });
}

function open(msg) {
    S.data = msg.data || {};
    S.cfg = msg.cfg || {};
    S.pages = (msg.pages && msg.pages.length) ? msg.pages : ['welcome', 'ready'];
    S.optOut = !!msg.optOut;
    S.i = 0; S.dir = 1;
    $('serverName').textContent = S.cfg.serverName || 'Vice Beach Roleplay';
    buildDots();
    $('app').hidden = false;
    render();
    startTimer();
}

window.addEventListener('message', (e) => {
    const m = e.data || {};
    if (m.action === 'open') open(m);
    else if (m.action === 'close') { clearInterval(S.timer); $('app').hidden = true; }
});

$('btnNext').addEventListener('click', next);
$('btnBack').addEventListener('click', back);
$('btnSkip').addEventListener('click', () => go(S.pages.length - 1));
$('btnPause').addEventListener('click', () => { S.paused = !S.paused; paintTimer(); });
window.addEventListener('keydown', (e) => {
    if ($('app').hidden) return;
    if (e.key === 'ArrowRight' || e.key === 'd' || e.key === 'D') next();
    else if (e.key === 'ArrowLeft' || e.key === 'a' || e.key === 'A') back();
    else if (e.key === 'Enter') next();
    else if (e.key === 'Escape') finish();
});

})();
