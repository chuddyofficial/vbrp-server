'use strict';
/* Gang menu NUI. Every piece of dynamic text is set with textContent; the server decides everything, this only renders. */

const RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'vbrp-gangmenu';

const $ = (id) => document.getElementById(id);
const S = {
    boot: null, tab: 'dashboard', perms: new Set(), renderToken: 0,
    ranks: [], editRank: null, vehCategory: 'all', logFilter: '', logOffset: 0, memberFilter: '',
    inviteTimer: null, modalCount: 0,
};

const ERRORS = {
    no_permission: 'Your rank does not allow that.',
    no_gang: 'You are not in a gang.',
    no_player: 'Player not found.',
    bad_grade: 'Your gang rank is not valid.',
    invalid_request: 'Invalid request.',
    rate_limited: 'Slow down a little.',
    slow_down: 'Slow down a little.',
    starting: 'The gang system is still starting.',
    server_error: 'Something went wrong on the server.',
    no_response: 'The server did not answer.',
    rank_too_low: 'You can only do that to members of a lower rank.',
    rank_too_high: 'That rank is not below your own.',
    boss_protected: 'Boss ranks cannot be changed by anyone else.',
    cannot_target_self: 'You cannot do that to yourself.',
    not_a_member: 'That person is no longer in your gang.',
    invalid_rank: 'That rank does not exist.',
    same_rank: 'They already have that rank.',
    last_boss: 'You are the last boss. Promote another boss before leaving.',
    failed: 'The action failed. Nothing was changed.',
    invalid_target: 'Enter a valid player ID.',
    player_offline: 'That player is not online.',
    already_in_gang: 'That player is already in a gang.',
    too_far: 'You are too far away.',
    recently_declined: 'That player declined recently. Try again later.',
    invite_pending: 'That player already has a pending invitation.',
    gang_full: 'The gang is full.',
    no_invite: 'There is no invitation to answer.',
    invite_expired: 'The invitation expired.',
    inviter_gone: 'The invitation is no longer valid.',
    invalid_gang: 'That gang no longer exists.',
    bank_unavailable: 'The gang account is unavailable right now.',
    invalid_amount: 'Enter a whole amount above zero.',
    invalid_account: 'Choose cash or bank.',
    over_deposit_cap: 'That is above the deposit limit.',
    over_withdraw_cap: 'That is above the withdrawal limit.',
    insufficient_money: 'You do not have that much.',
    insufficient_funds: 'The gang account does not have that much.',
    no_withdraw_allowance: 'Your rank has no withdrawal allowance.',
    over_rank_limit: 'That is above your remaining daily allowance.',
    over_gang_limit: 'The gang has reached its daily withdrawal limit.',
    cooldown: 'Please wait before another transaction.',
    no_garage: 'This gang has no garage configured.',
    not_available: 'That vehicle is not available.',
    invalid_vehicle: 'That vehicle is not on your gang list.',
    invalid_livery: 'That livery is not available.',
    rank_required: 'Your rank is too low for that vehicle.',
    level_required: 'Your gang level is too low for that vehicle.',
    fleet_full: 'The fleet already has the maximum of that model.',
    boss_only_purchase: 'Only a boss can buy vehicles that cost money.',
    already_out: 'You already have a gang vehicle out.',
    no_free_bay: 'All spawn spots are busy. Try again in a moment.',
    spawn_failed: 'The vehicle could not be spawned.',
    vehicle_occupied: 'Someone is inside that vehicle.',
    vehicle_too_far: 'The vehicle is too far from the garage.',
    no_vehicle: 'No vehicle found nearby.',
    invalid_label: 'Rank names use 2 to 24 letters, numbers, spaces, dots, dashes or apostrophes.',
    cannot_grant: 'You cannot grant a permission you do not have.',
    limit_too_high: 'You cannot set a limit above your own.',
    invalid_text: 'That text is not valid.',
    invalid_color: 'Choose a valid colour.',
};

function errText(res) {
    let t = ERRORS[res && res.error] || 'Something went wrong.';
    if (res && res.error === 'cooldown' && res.seconds) t = 'Please wait ' + res.seconds + 's before another transaction.';
    if (res && res.remaining != null && (res.error === 'over_rank_limit' || res.error === 'over_gang_limit')) t += ' Remaining: ' + money(res.remaining) + '.';
    if (res && res.max != null && (res.error === 'over_deposit_cap' || res.error === 'over_withdraw_cap' || res.error === 'limit_too_high')) t += ' Maximum: ' + money(res.max) + '.';
    return t;
}

/* ---------- helpers ---------- */

function h(tag, props, ...kids) {
    const e = document.createElement(tag);
    if (props) {
        for (const k of Object.keys(props)) {
            const v = props[k];
            if (v === undefined || v === null || v === false) continue;
            if (k === 'class') e.className = v;
            else if (k === 'text') e.textContent = v;
            else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
            else if (k === 'value') e.value = v;
            else if (k === 'checked' || k === 'disabled' || k === 'selected') e[k] = !!v;
            else e.setAttribute(k, v === true ? '' : v);
        }
    }
    for (const kid of kids.flat()) {
        if (kid === null || kid === undefined || kid === false) continue;
        e.appendChild(typeof kid === 'string' || typeof kid === 'number' ? document.createTextNode(String(kid)) : kid);
    }
    return e;
}

function money(n) {
    if (n === null || n === undefined || isNaN(n)) return '-';
    return '$' + Math.round(n).toLocaleString('en-US');
}
function num(n) { return Math.round(Number(n) || 0).toLocaleString('en-US'); }

function ago(ms) {
    if (!ms) return 'unknown';
    const s = Math.max(0, Math.floor((Date.now() - ms) / 1000));
    if (s < 60) return 'just now';
    const m = Math.floor(s / 60);
    if (m < 60) return m + ' min ago';
    const hr = Math.floor(m / 60);
    if (hr < 48) return hr + ' h ago';
    return Math.floor(hr / 24) + ' d ago';
}

async function post(name, body) {
    try {
        const r = await fetch('https://' + RES + '/' + name, {
            method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}),
        });
        return await r.json();
    } catch (e) {
        return { ok: false, error: 'no_response' };
    }
}

async function call(action, data, quiet) {
    const res = await post('call', { action, data: data || {} });
    if (!res || res.ok !== true) {
        if (!quiet) toast(errText(res), 'error');
    }
    return res || { ok: false, error: 'no_response' };
}

const can = (p) => S.perms.has(p);

function toast(text, kind) {
    const t = h('div', { class: 'toast ' + (kind || ''), role: 'status', text });
    $('toasts').appendChild(t);
    setTimeout(() => t.remove(), 4200);
}

function skeleton() {
    const wrap = h('div', { class: 'stack', 'aria-busy': 'true' });
    wrap.appendChild(h('div', { class: 'grid cols-4' }, [1, 2, 3, 4].map(() => h('div', { class: 'skel', style: 'height:92px' }))));
    wrap.appendChild(h('div', { class: 'skel', style: 'height:220px' }));
    wrap.appendChild(h('div', { class: 'skel', style: 'height:120px' }));
    return wrap;
}

function emptyState(text) { return h('div', { class: 'empty', text }); }
function errorState(res, retry) {
    return h('div', { class: 'stack' },
        h('div', { class: 'notice error', role: 'alert', text: errText(res) }),
        h('div', null, h('button', { class: 'btn', type: 'button', onclick: retry, text: 'Try again' })));
}

/* ---------- modals ---------- */

function openModal(build) {
    const root = $('modalRoot');
    const prevFocus = document.activeElement;
    const box = h('div', { class: 'modal', role: 'dialog', 'aria-modal': 'true' });
    const close = (result) => {
        box.remove();
        S.modalCount = Math.max(0, S.modalCount - 1);
        if (!root.childElementCount) root.classList.add('hidden');
        if (prevFocus && prevFocus.focus) prevFocus.focus();
        box._resolve && box._resolve(result);
    };
    const done = new Promise((res) => { box._resolve = res; });
    box._close = close;
    build(box, close);
    root.appendChild(box);
    root.classList.remove('hidden');
    S.modalCount++;
    const first = box.querySelector('[data-autofocus]') || box.querySelector('input, select, button');
    if (first) first.focus();
    box.addEventListener('keydown', (ev) => {
        if (ev.key !== 'Tab') return;
        const f = [...box.querySelectorAll('button, input, select, textarea')].filter((x) => !x.disabled);
        if (!f.length) return;
        const a = f[0], z = f[f.length - 1];
        if (ev.shiftKey && document.activeElement === a) { ev.preventDefault(); z.focus(); }
        else if (!ev.shiftKey && document.activeElement === z) { ev.preventDefault(); a.focus(); }
    });
    return done;
}

function confirmDialog(title, body, label, danger) {
    return openModal((box, close) => {
        box.append(
            h('h2', { text: title }),
            h('p', { text: body }),
            h('div', { class: 'row end' },
                h('button', { class: 'btn', type: 'button', onclick: () => close(false), text: 'Cancel' }),
                h('button', { class: 'btn ' + (danger ? 'btn-danger' : 'btn-primary'), type: 'button', 'data-autofocus': '', onclick: () => close(true), text: label || 'Confirm' })));
    });
}

function closeTopModal() {
    const root = $('modalRoot');
    const last = root.lastElementChild;
    if (last && last._close) { last._close(false); return true; }
    return false;
}

/* ---------- shell ---------- */

const NAV = [
    { id: 'dashboard', label: 'Dashboard' },
    { id: 'members', label: 'Members' },
    { id: 'funds', label: 'Funds' },
    { id: 'stash', label: 'Stash', show: () => S.boot.hasStash },
    { id: 'vehicles', label: 'Vehicles' },
    { id: 'territories', label: 'Territories' },
    { id: 'ranks', label: 'Ranks and permissions' },
    { id: 'logs', label: 'Activity log', show: () => can('view_logs') },
    { id: 'settings', label: 'Settings' },
];

function buildNav() {
    const nav = $('nav');
    nav.replaceChildren();
    for (const item of NAV) {
        if (item.show && !item.show()) continue;
        nav.appendChild(h('button', {
            type: 'button', text: item.label, 'data-tab': item.id,
            'aria-current': item.id === S.tab ? 'page' : null,
            onclick: () => go(item.id),
        }));
    }
}

function applyIdentity() {
    const b = S.boot;
    document.documentElement.style.setProperty('--gang', /^#[0-9a-fA-F]{6}$/.test(b.gang.color) ? b.gang.color : '#6ea8fe');
    $('brandName').textContent = b.gang.label;
    $('brandRank').textContent = b.me.rank + (b.me.isBoss ? ' (boss)' : '');
    $('topMotto').textContent = b.gang.motto || '';
}

function setTitle(text) { $('topTitle').textContent = text; }

function go(tab) {
    S.tab = tab;
    S.editRank = null;
    for (const b of $('nav').children) b.setAttribute('aria-current', b.dataset.tab === tab ? 'page' : 'false');
    render();
}

async function render() {
    const token = ++S.renderToken;
    const view = $('view');
    const retry = () => render();
    view.replaceChildren(skeleton());
    const item = NAV.find((n) => n.id === S.tab) || NAV[0];
    setTitle(item.label);
    let node;
    try {
        node = await VIEWS[S.tab]();
    } catch (e) {
        node = errorState({ error: 'server_error' }, retry);
    }
    if (token !== S.renderToken) return;
    view.replaceChildren(node);
    view.scrollTop = 0;
}

/* ---------- dashboard ---------- */

const VIEWS = {};

function statCard(label, value, sub, bar) {
    return h('div', { class: 'card' },
        h('div', { class: 'stat-label', text: label }),
        h('div', { class: 'stat-value', text: value }),
        sub ? h('div', { class: 'stat-sub', text: sub }) : null,
        bar !== undefined ? h('div', { class: 'bar' }, h('span', { style: 'width:' + Math.round(bar * 100) + '%' })) : null);
}

VIEWS.dashboard = async () => {
    const res = await call('dashboard.get', {}, true);
    if (!res.ok) return errorState(res, render);
    const st = res.stats;
    $('topLevel').textContent = 'Level ' + st.level + ' - ' + st.title;

    const nextText = st.nextRep ? num(st.rep) + ' / ' + num(st.nextRep) + ' to level ' + st.nextLevel : 'Maximum level reached';
    const caps = res.repCaps;
    let capText = '';
    if (caps.hourRoom !== null && caps.hourRoom !== undefined) capText = num(caps.hourRoom) + ' rep left this hour';
    else if (caps.hourly === 0) capText = 'No hourly cap';

    const statusClass = res.status === 'Contested' ? 'tag boss' : (res.status === 'Active' ? 'tag ok' : 'tag');
    const root = h('div', { class: 'stack' });

    root.appendChild(h('div', { class: 'grid cols-4' },
        statCard('Reputation', num(st.rep), capText),
        statCard('Level', String(st.level), nextText, st.progress),
        statCard('Gang funds', res.funds.balance === null || res.funds.balance === undefined ? (res.funds.bankOnline ? 'Hidden' : 'Unavailable') : money(res.funds.balance), 'Shared gang account'),
        statCard('Members online', res.members.online + ' / ' + res.members.total, 'Capacity ' + res.members.max)));

    const acts = h('div', { class: 'list' });
    if (!res.activities.length) acts.appendChild(h('div', { class: 'muted', text: 'No operations data available for your rank.' }));
    for (const a of res.activities) {
        acts.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: a.label }), h('span', { class: a.hot ? 'hot' : '', text: a.value })));
    }
    const feed = h('div', { class: 'list' });
    if (!res.feed.length) feed.appendChild(h('div', { class: 'muted', text: 'Nothing recorded yet.' }));
    for (const f of res.feed) {
        feed.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: f.text }), h('span', { class: 'when', text: ago(f.t) })));
    }

    root.appendChild(h('div', { class: 'grid cols-2' },
        h('div', { class: 'card' }, h('div', { class: 'row between' }, h('h2', { text: 'Status' }), h('span', { class: statusClass, text: res.status })), acts),
        h('div', { class: 'card' }, h('h2', { text: 'Recent activity' }), feed)));

    const steps = h('div', { class: 'steps' });
    for (const p of res.progression) {
        steps.appendChild(h('div', { class: 'step' + (p.reached ? ' reached' : '') },
            h('span', { class: 'lv', text: String(p.level) }),
            h('span', null, p.title, p.unlocks && p.unlocks.length ? h('small', { text: ' - ' + p.unlocks.join(', ') }) : null),
            h('small', { text: num(p.rep) + ' rep' })));
    }
    root.appendChild(h('div', { class: 'card' }, h('h2', { text: 'Progression' }), steps,
        h('p', { class: 'hint', text: 'Reputation gains are capped per hour (' + num(caps.hourly) + ') and per day (' + num(caps.daily) + ') so a gang cannot be farmed up.' })));
    return root;
};

/* ---------- members ---------- */

function nextGrade(ranks, level, up) {
    let best = null;
    for (const r of ranks) {
        if (up && r.level > level && (best === null || r.level < best)) best = r.level;
        if (!up && r.level < level && (best === null || r.level > best)) best = r.level;
    }
    return best;
}

VIEWS.members = async () => {
    const res = await call('members.list', {}, true);
    if (!res.ok) return errorState(res, render);
    S.ranks = res.ranks;
    const rankName = (lv) => (res.ranks.find((r) => r.level === lv) || {}).name || ('Grade ' + lv);

    const root = h('div', { class: 'stack' });
    const search = h('input', { type: 'text', placeholder: 'Search members', 'aria-label': 'Search members', value: S.memberFilter, maxlength: '40' });
    const tbody = h('tbody');

    const draw = () => {
        tbody.replaceChildren();
        const q = S.memberFilter.trim().toLowerCase();
        const rows = res.members.filter((m) => !q || m.name.toLowerCase().includes(q) || m.rank.toLowerCase().includes(q));
        if (!rows.length) {
            tbody.appendChild(h('tr', null, h('td', { colspan: '4', class: 'muted', text: 'No members match.' })));
            return;
        }
        for (const m of rows) tbody.appendChild(memberRow(m));
    };

    const memberRow = (m) => {
        const up = nextGrade(res.ranks, m.level, true);
        const down = nextGrade(res.ranks, m.level, false);
        const allowed = new Set(m.can.grades);
        const actions = h('td', { class: 'actions' });

        const setRank = async (lv, mode) => {
            const name = rankName(lv);
            if (mode !== 'promote') {
                const ok = await confirmDialog('Change rank', 'Change ' + m.name + ' to ' + name + '?', 'Change rank', mode === 'demote');
                if (!ok) return;
            }
            const r = await call('members.setRank', { cid: m.cid, mode, level: lv });
            if (r.ok) { toast(m.name + ' is now ' + r.rank + '.', 'ok'); render(); }
        };

        if (up !== null && allowed.has(up)) actions.appendChild(h('button', { class: 'btn btn-sm', type: 'button', text: 'Promote', onclick: () => setRank(up, 'promote') }));
        if (down !== null && allowed.has(down)) actions.appendChild(h('button', { class: 'btn btn-sm', type: 'button', text: 'Demote', onclick: () => setRank(down, 'demote') }));
        if (m.can.grades.length > 0) {
            const sel = h('select', { 'aria-label': 'Set rank for ' + m.name },
                h('option', { value: '', text: 'Set rank' }),
                m.can.grades.map((lv) => h('option', { value: String(lv), text: rankName(lv) })));
            sel.addEventListener('change', () => {
                const lv = parseInt(sel.value, 10);
                sel.value = '';
                if (!isNaN(lv)) setRank(lv, 'set');
            });
            actions.appendChild(sel);
        }
        if (m.can.remove) {
            actions.appendChild(h('button', {
                class: 'btn btn-sm btn-danger', type: 'button', text: 'Remove',
                onclick: async () => {
                    const ok = await confirmDialog('Remove member', 'Remove ' + m.name + ' from the gang? They lose access to everything the gang owns.', 'Remove', true);
                    if (!ok) return;
                    const r = await call('members.remove', { cid: m.cid });
                    if (r.ok) { toast(m.name + ' was removed.', 'ok'); render(); }
                },
            }));
        }

        return h('tr', null,
            h('td', null, h('span', { class: 'dot' + (m.online ? ' on' : ''), 'aria-hidden': 'true' }), m.name, m.isSelf ? h('span', { class: 'muted', text: ' (you)' }) : null),
            h('td', null, h('span', { class: 'tag' + (m.isBoss ? ' boss' : ''), text: m.rank })),
            h('td', { class: 'muted', text: m.online ? 'Online' : 'Seen ' + ago(m.lastSeen) }),
            actions);
    };

    search.addEventListener('input', () => { S.memberFilter = search.value; draw(); });

    root.appendChild(h('div', { class: 'row between' },
        h('div', { class: 'row grow' }, h('div', { class: 'grow', style: 'max-width:320px' }, search),
            h('span', { class: 'muted', text: res.members.length + ' of ' + res.max + ' members' })),
        can('invite') ? h('button', { class: 'btn btn-primary', type: 'button', text: 'Invite player', onclick: inviteDialog }) : null));

    root.appendChild(h('div', { class: 'table-wrap' },
        h('table', null,
            h('thead', null, h('tr', null, h('th', { text: 'Member' }), h('th', { text: 'Rank' }), h('th', { text: 'Status' }), h('th', { text: '' }))),
            tbody)));
    draw();
    return root;
};

async function inviteDialog() {
    const nearby = await call('members.nearby', {}, true);
    openModal((box, close) => {
        const list = h('div', { class: 'list' });
        if (nearby.ok && nearby.players.length) {
            for (const p of nearby.players) {
                list.appendChild(h('div', { class: 'list-item' },
                    h('span', { class: 'text', text: p.name + '  (ID ' + p.id + ')' }),
                    h('button', { class: 'btn btn-sm', type: 'button', text: 'Invite', onclick: () => send(p.id) })));
            }
        } else {
            list.appendChild(h('div', { class: 'muted', text: nearby.ok ? 'No one without a gang is nearby.' : errText(nearby) }));
        }
        const idInput = h('input', { type: 'number', min: '1', placeholder: 'Player ID', 'aria-label': 'Player ID', 'data-autofocus': '' });
        const send = async (id) => {
            const r = await call('members.invite', { target: id });
            if (r.ok) { toast('Invitation sent to ' + r.name + '.', 'ok'); close(true); }
        };
        box.append(
            h('h2', { text: 'Invite player' }),
            h('p', { text: 'The player must be online, close to you, and not in a gang. They can accept or decline.' }),
            h('div', { class: 'stack' },
                h('div', null, h('span', { class: 'field-label', text: 'Nearby players' }), list),
                h('div', null, h('span', { class: 'field-label', text: 'Or enter a player ID' }),
                    h('div', { class: 'row' }, h('div', { class: 'grow' }, idInput),
                        h('button', { class: 'btn', type: 'button', text: 'Invite', onclick: () => { const v = parseInt(idInput.value, 10); if (v > 0) send(v); } })))),
            h('div', { class: 'row end' }, h('button', { class: 'btn', type: 'button', text: 'Close', onclick: () => close(false) })));
    });
}

/* ---------- funds ---------- */

VIEWS.funds = async () => {
    const res = await call('funds.get', {}, true);
    if (!res.ok) return errorState(res, render);
    const root = h('div', { class: 'stack' });
    if (!res.bankOnline) root.appendChild(h('div', { class: 'notice warn', text: 'The gang account is unavailable right now.' }));

    root.appendChild(h('div', { class: 'grid cols-4' },
        statCard('Gang account', res.balance === null || res.balance === undefined ? 'Hidden' : money(res.balance), 'Shared with turf income'),
        statCard('Your cash', money(res.wallet.cash), 'Bank ' + money(res.wallet.bank)),
        statCard('Your daily allowance', res.rankLimit > 0 ? money(res.remainingToday) : 'None', res.rankLimit > 0 ? 'of ' + money(res.rankLimit) + ' per 24 h' : 'Your rank cannot withdraw'),
        statCard('Gang withdrawn today', money(res.gangUsedToday), res.gangLimit > 0 ? 'limit ' + money(res.gangLimit) : 'no gang limit')));

    const makeForm = (kind) => {
        const amount = h('input', { type: 'number', min: String(res.minAmount), step: '1', inputmode: 'numeric', placeholder: 'Amount', 'aria-label': kind + ' amount' });
        const account = h('select', { 'aria-label': 'Account' }, res.accounts.map((a) => h('option', { value: a, text: a === 'cash' ? 'Cash' : 'Bank' })));
        const max = kind === 'Deposit' ? res.maxDeposit : res.maxWithdraw;
        const btn = h('button', { class: 'btn btn-primary', type: 'button', text: kind });
        btn.addEventListener('click', async () => {
            const v = parseInt(amount.value, 10);
            if (!v || v < res.minAmount) { toast(ERRORS.invalid_amount, 'error'); return; }
            const ok = await confirmDialog(kind + ' ' + money(v), (kind === 'Deposit' ? 'Pay ' : 'Withdraw ') + money(v) + (kind === 'Deposit' ? ' from your ' : ' to your ') + account.value + (kind === 'Deposit' ? ' into the gang account?' : '?'), kind, false);
            if (!ok) return;
            btn.disabled = true;
            const r = await call(kind === 'Deposit' ? 'funds.deposit' : 'funds.withdraw', { amount: v, account: account.value });
            btn.disabled = false;
            if (r.ok) { toast(kind + ' complete.', 'ok'); render(); }
        });
        return h('div', { class: 'card' }, h('h2', { text: kind }),
            h('div', { class: 'stack' },
                h('div', { class: 'row' }, h('div', { class: 'grow' }, amount), h('div', null, account)),
                h('div', { class: 'hint', text: 'Up to ' + money(max) + ' per transaction.' }),
                h('div', null, btn)));
    };

    const forms = [];
    if (res.canDeposit) forms.push(makeForm('Deposit'));
    if (res.canWithdraw) forms.push(makeForm('Withdraw'));
    if (forms.length) root.appendChild(h('div', { class: 'grid cols-2' }, forms));
    else root.appendChild(h('div', { class: 'notice', text: 'Your rank cannot deposit or withdraw.' }));

    if (can('view_logs') || can('manage_funds')) {
        const tb = h('tbody');
        if (!res.history.length) tb.appendChild(h('tr', null, h('td', { colspan: '4', class: 'muted', text: 'No transactions yet.' })));
        for (const t of res.history) {
            tb.appendChild(h('tr', null,
                h('td', { class: 'muted', text: ago(t.t) }),
                h('td', null, h('span', { class: 'tag', text: t.type })),
                h('td', { text: t.who + (t.reason ? ' - ' + t.reason : '') }),
                h('td', { class: 'num', text: (t.amount < 0 ? '-' : '+') + money(Math.abs(t.amount)) })));
        }
        root.appendChild(h('div', null, h('div', { class: 'section-title', text: 'Transaction history' }),
            h('div', { class: 'table-wrap' }, h('table', null,
                h('thead', null, h('tr', null, h('th', { text: 'When' }), h('th', { text: 'Type' }), h('th', { text: 'Details' }), h('th', { class: 'num', text: 'Amount' }))), tb))));
    }
    return root;
};

/* ---------- stash ---------- */

VIEWS.stash = async () => {
    const allowed = can('manage_stash');
    const btn = h('button', { class: 'btn btn-primary', type: 'button', text: 'Open stash', disabled: !allowed });
    btn.addEventListener('click', async () => {
        btn.disabled = true;
        const r = await call('stash.open', {});
        btn.disabled = !allowed;
        if (r.ok) post('close', {});
    });
    return h('div', { class: 'stack' },
        h('div', { class: 'card' }, h('h2', { text: 'Gang stash' }),
            h('p', { class: 'muted', text: 'Shared storage for the whole gang. You must be standing at the stash location, and your rank needs the stash permission.' }),
            h('div', { style: 'margin-top:14px' }, btn),
            allowed ? null : h('p', { class: 'hint', text: 'Your rank does not have stash access.' })));
};

/* ---------- vehicles ---------- */

VIEWS.vehicles = async () => {
    const res = await call('vehicles.list', {}, true);
    if (!res.ok) return errorState(res, render);
    const root = h('div', { class: 'stack' });
    if (!res.configured) return emptyState('This gang has no garage configured.');
    if (!res.near) root.appendChild(h('div', { class: 'notice warn', text: 'You are not at the gang garage. You can browse here, but taking out, returning and adding vehicles needs you at the garage.' }));

    const tabs = h('div', { class: 'tabs', role: 'group', 'aria-label': 'Vehicle categories' });
    const cats = [{ key: 'all', label: 'All' }, ...res.categories];
    const body = h('div', { class: 'stack' });

    const draw = () => {
        for (const b of tabs.children) b.setAttribute('aria-pressed', b.dataset.key === S.vehCategory ? 'true' : 'false');
        body.replaceChildren();
        const inCat = (v) => S.vehCategory === 'all' || v.category === S.vehCategory;

        const cards = h('div', { class: 'grid cols-2' });
        for (const v of res.catalog.filter(inCat)) cards.appendChild(catalogCard(v));
        body.appendChild(h('div', null, h('div', { class: 'section-title', text: 'Fleet catalogue' }),
            res.catalog.some(inCat) ? cards : emptyState('No vehicles in this category.')));

        const stored = res.stored.filter((v) => {
            const c = res.catalog.find((x) => x.model === v.model);
            return !c || inCat(c);
        });
        const storedList = h('div', { class: 'table-wrap' }, h('table', null,
            h('thead', null, h('tr', null, h('th', { text: 'Vehicle' }), h('th', { text: 'Plate' }), h('th', { text: 'Condition' }), h('th', { text: '' }))),
            h('tbody', null, stored.length ? stored.map(storedRow) : h('tr', null, h('td', { colspan: '4', class: 'muted', text: 'No stored vehicles.' })))));
        body.appendChild(h('div', null, h('div', { class: 'section-title', text: 'In the garage' }), storedList));

        if (res.out.length) {
            body.appendChild(h('div', null, h('div', { class: 'section-title', text: 'Out on the street' }),
                h('div', { class: 'table-wrap' }, h('table', null,
                    h('thead', null, h('tr', null, h('th', { text: 'Vehicle' }), h('th', { text: 'Plate' }), h('th', { text: 'Held by' }), h('th', { text: '' }))),
                    h('tbody', null, res.out.map(outRow))))));
        }
    };

    const catalogCard = (v) => {
        let liverySel = null;
        if (v.liveries && v.liveries.length) {
            liverySel = h('select', { 'aria-label': 'Livery for ' + v.label }, v.liveries.map((l) => h('option', { value: String(l), text: 'Livery ' + l })));
        }
        const add = h('button', { class: 'btn btn-sm', type: 'button', text: v.price > 0 ? 'Add for ' + money(v.price) : 'Add to fleet' });
        add.disabled = !(res.canManage && res.near && v.canAdd);
        add.addEventListener('click', async () => {
            const ok = await confirmDialog('Add vehicle', 'Add a ' + v.label + ' to the gang fleet' + (v.price > 0 ? ' for ' + money(v.price) + ' from the gang account?' : '?'), 'Add', false);
            if (!ok) return;
            const payload = { model: v.model };
            if (liverySel) payload.livery = parseInt(liverySel.value, 10);
            const r = await call('vehicles.issue', payload);
            if (r.ok) { toast(v.label + ' added to the fleet.', 'ok'); render(); }
        });
        return h('div', { class: 'card veh' },
            h('div', { class: 'row between' }, h('span', { class: 'veh-name', text: v.label }), h('span', { class: 'muted', text: v.price > 0 ? money(v.price) : 'Free' })),
            h('div', { class: 'veh-meta' },
                h('span', { class: 'tag' + (v.allowed ? '' : ' boss'), text: v.rankLabel + '+' }),
                v.minLevel > 1 ? h('span', { class: 'tag', text: 'Level ' + v.minLevel }) : null,
                h('span', { class: 'tag', text: v.stored + ' stored, ' + v.out + ' out, ' + v.total + '/' + v.fleetSize })),
            !v.allowed ? h('div', { class: 'hint', text: ERRORS[v.reason] || '' }) : null,
            res.canManage ? h('div', { class: 'row' }, liverySel ? h('div', { class: 'grow' }, liverySel) : null, add) : null);
    };

    const storedRow = (v) => {
        const btn = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Take out', disabled: !(v.allowed && res.near) });
        btn.addEventListener('click', async () => {
            btn.disabled = true;
            const r = await post('takeOutVehicle', { plate: v.plate });
            if (!r.ok) { toast(errText(r), 'error'); btn.disabled = false; }
        });
        return h('tr', null,
            h('td', { text: v.label }),
            h('td', { class: 'muted', text: v.plate }),
            h('td', { class: 'muted', text: v.condition + '%, fuel ' + v.fuel + '%' }),
            h('td', { class: 'actions' },
                v.allowed ? null : h('span', { class: 'muted', text: ERRORS[v.reason] || '' }),
                btn,
                res.canManage ? h('button', {
                    class: 'btn btn-sm btn-danger', type: 'button', text: 'Remove',
                    onclick: async () => {
                        const ok = await confirmDialog('Remove from fleet', 'Permanently remove ' + v.label + ' (' + v.plate + ') from the gang fleet? This cannot be undone.', 'Remove', true);
                        if (!ok) return;
                        const r = await call('vehicles.remove', { plate: v.plate });
                        if (r.ok) { toast('Vehicle removed.', 'ok'); render(); }
                    },
                }) : null));
    };

    const outRow = (v) => h('tr', null,
        h('td', { text: v.label }),
        h('td', { class: 'muted', text: v.plate }),
        h('td', { class: 'muted', text: v.holder || 'Unknown' }),
        h('td', { class: 'actions' }, h('button', {
            class: 'btn btn-sm', type: 'button', text: 'Recall',
            onclick: async () => {
                const ok = await confirmDialog('Recall vehicle', 'Send ' + v.label + ' (' + v.plate + ') back to the garage? It is removed from the street.', 'Recall', true);
                if (!ok) return;
                const r = await call('vehicles.recall', { plate: v.plate });
                if (r.ok) { toast('Vehicle recalled.', 'ok'); render(); }
            },
        })));

    for (const c of cats) {
        tabs.appendChild(h('button', { type: 'button', text: c.label, 'data-key': c.key, onclick: () => { S.vehCategory = c.key; draw(); } }));
    }

    root.appendChild(h('div', { class: 'row between' }, tabs,
        h('button', {
            class: 'btn', type: 'button', text: 'Return my vehicle', disabled: !res.near,
            onclick: async () => {
                const r = await post('storeVehicle', {});
                if (r.ok) { toast('Vehicle returned.', 'ok'); render(); } else toast(errText(r), 'error');
            },
        })));
    root.appendChild(body);
    draw();
    return root;
};

/* ---------- territories ---------- */

VIEWS.territories = async () => {
    const res = await call('territories.list', {}, true);
    if (!res.ok) return errorState(res, render);
    if (!res.available) return emptyState('Territory data is unavailable (qb-gangs is not running or needs the export patch).');
    const root = h('div', { class: 'stack' });

    const sum = [statCard('Territories held', res.owned + ' of ' + res.total, res.contested ? res.contested + ' contested' : 'None contested')];
    if (res.income) {
        sum.push(statCard('Income', money(res.income.total), 'every ' + res.income.everyMinutes + ' min'));
        sum.push(statCard('Capture time', res.income.captureSeconds + ' s', res.income.minPlayers + ' members needed inside'));
    }
    root.appendChild(h('div', { class: 'grid cols-4' }, sum));

    const tb = h('tbody');
    for (const t of res.list) {
        tb.appendChild(h('tr', null,
            h('td', { text: t.name }),
            h('td', null, h('span', { class: 'tag' + (t.mine ? ' accent' : ''), text: t.ownerLabel })),
            h('td', null, h('span', { class: t.status === 'Under attack' || t.status === 'Capturing' || t.status === 'Contested' ? 'hot' : 'muted', text: t.status }),
                t.capturingLabel ? h('span', { class: 'muted', text: ' - ' + t.capturingLabel + (t.progress !== undefined ? ' ' + Math.round(t.progress * 100) + '%' : '') }) : null)));
    }
    root.appendChild(h('div', { class: 'table-wrap' }, h('table', null,
        h('thead', null, h('tr', null, h('th', { text: 'Territory' }), h('th', { text: 'Owner' }), h('th', { text: 'Status' }))), tb)));
    if (!res.detail) root.appendChild(h('p', { class: 'hint', text: 'Capture progress of other gangs and income details need the territories permission.' }));

    if (res.drugs && res.drugs.available) {
        const d = res.drugs;
        root.appendChild(h('div', { class: 'card' }, h('h2', { text: 'Drug operations' }),
            h('div', { class: 'list' },
                h('div', { class: 'list-item' }, h('span', { text: 'Product' }), h('span', { text: String(d.item) })),
                h('div', { class: 'list-item' }, h('span', { text: 'Pickup points' }), h('span', { text: String(d.pickupPoints) })),
                h('div', { class: 'list-item' }, h('span', { text: 'Sell points' }), h('span', { text: String(d.sellPoints) })),
                h('div', { class: 'list-item' }, h('span', { text: 'Pickup cooldown' }), h('span', { text: d.pickupCooldown + ' s' })),
                h('div', { class: 'list-item' }, h('span', { text: 'Sell cooldown' }), h('span', { text: d.sellCooldown + ' s' })),
                h('div', { class: 'list-item' }, h('span', { text: 'Sale price' }), h('span', { text: money(d.sellPriceMin) + ' - ' + money(d.sellPriceMax) })))));
    }
    return root;
};

/* ---------- ranks and permissions ---------- */

VIEWS.ranks = async () => {
    const res = await call('perms.get', {}, true);
    if (!res.ok) return errorState(res, render);
    const catalog = S.boot.permissionCatalog;
    const mine = new Set(res.mine);
    const root = h('div', { class: 'stack' });
    root.appendChild(h('p', { class: 'muted', text: 'Rank names and permissions apply to the whole gang. You can only edit ranks below your own, and only grant permissions you hold yourself. The boss rank always has every permission.' }));

    const ranks = [...res.ranks].sort((a, b) => b.level - a.level);
    for (const r of ranks) root.appendChild(S.editRank === r.level ? rankEditor(r, catalog, mine, res) : rankCard(r, catalog));
    return root;
};

function rankCard(r, catalog) {
    const has = new Set(r.perms);
    const chips = h('div', { class: 'chips' });
    for (const p of catalog) if (has.has(p.key)) chips.appendChild(h('span', { class: 'tag', text: p.label }));
    if (!chips.childElementCount) chips.appendChild(h('span', { class: 'muted', text: 'No permissions' }));
    return h('div', { class: 'rank-card' },
        h('div', { class: 'rank-head' },
            h('div', { class: 'row' }, h('strong', { text: r.name }),
                r.isBoss ? h('span', { class: 'tag boss', text: 'Boss' }) : null,
                r.custom ? h('span', { class: 'tag accent', text: 'Customised' }) : null,
                r.name !== r.baseName ? h('span', { class: 'muted', text: 'was ' + r.baseName }) : null),
            h('div', { class: 'row' },
                h('span', { class: 'muted', text: r.withdrawLimit > 0 ? 'Withdraw up to ' + money(r.withdrawLimit) + ' per day' : 'No withdrawals' }),
                r.canRename ? h('button', { class: 'btn btn-sm', type: 'button', text: r.isBoss ? 'Rename' : 'Edit', onclick: () => { S.editRank = r.level; render(); } }) : null)),
        r.isBoss ? h('p', { class: 'hint', text: 'Has every permission.' }) : chips);
}

function rankEditor(r, catalog, mine, res) {
    const has = new Set(r.perms);
    const nameInput = h('input', { type: 'text', value: r.name, maxlength: '24', 'aria-label': 'Rank name', 'data-autofocus': '' });
    const limit = h('input', { type: 'number', min: '0', max: String(res.maxLimit), step: '1', value: String(r.withdrawLimit), 'aria-label': 'Daily withdrawal limit' });
    const boxes = {};
    const grid = h('div', { class: 'perm-grid' });
    if (!r.isBoss) {
        for (const p of catalog) {
            const allowed = mine.has(p.key) || has.has(p.key);
            const cb = h('input', { type: 'checkbox', checked: has.has(p.key), disabled: !allowed });
            boxes[p.key] = cb;
            grid.appendChild(h('label', { class: 'perm' + (allowed ? '' : ' disabled') }, cb, h('span', null, h('b', { text: p.label }), h('small', { text: p.desc }))));
        }
    }
    const save = h('button', { class: 'btn btn-primary', type: 'button', text: 'Save' });
    save.addEventListener('click', async () => {
        const payload = { level: r.level, label: nameInput.value };
        if (!r.isBoss) {
            payload.permissions = {};
            for (const k of Object.keys(boxes)) if (boxes[k].checked) payload.permissions[k] = true;
            payload.withdrawLimit = parseInt(limit.value, 10) || 0;
        }
        save.disabled = true;
        const out = await call('perms.save', payload);
        save.disabled = false;
        if (out.ok) { toast('Rank saved.', 'ok'); S.editRank = null; render(); }
    });
    return h('div', { class: 'rank-card', style: 'border-color: var(--accent-line)' },
        h('div', { class: 'rank-head' }, h('strong', { text: 'Editing ' + r.baseName }), r.isBoss ? h('span', { class: 'tag boss', text: 'Boss' }) : null),
        h('div', { class: 'grid cols-2', style: 'margin-top:12px' },
            h('label', { class: 'field' }, h('span', { class: 'field-label', text: 'Rank name' }), nameInput),
            r.isBoss ? null : h('label', { class: 'field' }, h('span', { class: 'field-label', text: 'Daily withdrawal limit (0 = none)' }), limit)),
        r.isBoss ? h('p', { class: 'hint', text: 'Boss permissions cannot be changed.' }) : grid,
        h('div', { class: 'row end', style: 'margin-top:14px' },
            r.custom ? h('button', {
                class: 'btn btn-danger', type: 'button', text: 'Reset to default',
                onclick: async () => {
                    const ok = await confirmDialog('Reset rank', 'Reset ' + r.baseName + ' to the server defaults? Its custom name and permissions are removed.', 'Reset', true);
                    if (!ok) return;
                    const out = await call('perms.reset', { level: r.level });
                    if (out.ok) { toast('Rank reset.', 'ok'); S.editRank = null; render(); }
                },
            }) : null,
            h('button', { class: 'btn', type: 'button', text: 'Cancel', onclick: () => { S.editRank = null; render(); } }),
            save));
}

/* ---------- logs ---------- */

VIEWS.logs = async () => {
    const res = await call('logs.list', { offset: S.logOffset, filter: S.logFilter || null }, true);
    if (!res.ok) return errorState(res, render);
    const root = h('div', { class: 'stack' });

    const sel = h('select', { 'aria-label': 'Filter by action' }, h('option', { value: '', text: 'All actions' }),
        res.actions.map((a) => h('option', { value: a, selected: a === S.logFilter, text: a.replace(/_/g, ' ') })));
    sel.addEventListener('change', () => { S.logFilter = sel.value; S.logOffset = 0; render(); });
    root.appendChild(h('div', { class: 'row' }, h('div', { style: 'width:240px' }, sel)));

    const list = h('div', { class: 'card' });
    const items = h('div', { class: 'list' });
    if (!res.logs.length) items.appendChild(h('div', { class: 'muted', text: 'No entries.' }));
    for (const l of res.logs) items.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: l.text }), h('span', { class: 'when', text: ago(l.t) })));
    list.appendChild(items);
    root.appendChild(list);

    root.appendChild(h('div', { class: 'row end' },
        h('button', { class: 'btn', type: 'button', text: 'Newer', disabled: res.offset === 0, onclick: () => { S.logOffset = Math.max(0, res.offset - res.pageSize); render(); } }),
        h('button', { class: 'btn', type: 'button', text: 'Older', disabled: !res.hasMore, onclick: () => { S.logOffset = res.offset + res.pageSize; render(); } })));
    return root;
};

/* ---------- settings ---------- */

VIEWS.settings = async () => {
    const res = await call('settings.get', {}, true);
    if (!res.ok) return errorState(res, render);
    const editable = res.canEdit;
    const motto = h('input', { type: 'text', value: res.motto, maxlength: '80', disabled: !editable, 'aria-label': 'Motto' });
    const desc = h('textarea', { maxlength: '400', disabled: !editable, 'aria-label': 'Description' });
    desc.value = res.description;
    const color = h('input', { type: 'color', value: /^#[0-9a-fA-F]{6}$/.test(res.color) ? res.color : '#6ea8fe', disabled: !editable, 'aria-label': 'Gang colour' });
    const save = h('button', { class: 'btn btn-primary', type: 'button', text: 'Save settings', disabled: !editable });
    save.addEventListener('click', async () => {
        save.disabled = true;
        const out = await call('settings.save', { motto: motto.value, description: desc.value, color: color.value });
        save.disabled = false;
        if (out.ok) {
            toast('Settings saved.', 'ok');
            S.boot.gang.motto = out.motto;
            S.boot.gang.color = out.color;
            applyIdentity();
        }
    });
    return h('div', { class: 'card', style: 'max-width:640px' },
        h('div', { class: 'stack' },
            h('label', { class: 'field' }, h('span', { class: 'field-label', text: 'Motto' }), motto),
            h('label', { class: 'field' }, h('span', { class: 'field-label', text: 'Description' }), desc),
            h('div', null, h('span', { class: 'field-label', text: 'Colour' }), color),
            editable ? h('div', null, save) : h('p', { class: 'hint', text: 'Only ranks with the settings permission can edit this.' })));
};

/* ---------- open / close / invite ---------- */

function openApp(boot, tab) {
    S.boot = boot;
    S.perms = new Set(boot.me.perms);
    S.tab = NAV.some((n) => n.id === tab) ? tab : 'dashboard';
    S.editRank = null;
    S.logOffset = 0;
    S.memberFilter = '';
    $('topLevel').textContent = '';
    applyIdentity();
    buildNav();
    $('app').classList.remove('hidden');
    render();
}

function closeApp() {
    $('app').classList.add('hidden');
    $('modalRoot').replaceChildren();
    $('modalRoot').classList.add('hidden');
    S.modalCount = 0;
    S.renderToken++;
}

function requestClose() { post('close', {}); }

$('closeBtn').addEventListener('click', requestClose);
$('leaveBtn').addEventListener('click', async () => {
    const ok = await confirmDialog('Leave gang', 'Leave ' + S.boot.gang.label + '? You will have to be invited again to rejoin.', 'Leave gang', true);
    if (!ok) return;
    const r = await call('members.leave', {});
    if (r.ok) requestClose();
});

function showInvite(info) {
    $('inviteText').textContent = info.from + ' invited you to join ' + info.gang + '.';
    $('invite').classList.remove('hidden');
    $('inviteYes').focus();
    const total = info.seconds || 60;
    let left = total;
    const bar = $('inviteBar');
    bar.style.width = '100%';
    clearInterval(S.inviteTimer);
    S.inviteTimer = setInterval(() => {
        left--;
        bar.style.width = Math.max(0, (left / total) * 100) + '%';
        if (left <= 0) hideInvite();
    }, 1000);
}
function hideInvite() {
    clearInterval(S.inviteTimer);
    $('invite').classList.add('hidden');
}
async function answerInvite(accept) {
    hideInvite();
    const r = await post('inviteRespond', { accept });
    if (r && r.ok === false) toast(errText(r), 'error');
    else if (accept && r && r.ok) toast('You joined the gang.', 'ok');
}
$('inviteYes').addEventListener('click', () => answerInvite(true));
$('inviteNo').addEventListener('click', () => answerInvite(false));

window.addEventListener('message', (ev) => {
    const d = ev.data || {};
    if (d.action === 'open') openApp(d.boot, d.tab);
    else if (d.action === 'close') closeApp();
    else if (d.action === 'invite') showInvite(d);
    else if (d.action === 'inviteClosed') hideInvite();
});

document.addEventListener('keydown', (ev) => {
    if (ev.key !== 'Escape') return;
    if (S.modalCount > 0) { closeTopModal(); ev.preventDefault(); return; }
    if (!$('app').classList.contains('hidden')) { requestClose(); ev.preventDefault(); return; }
    if (!$('invite').classList.contains('hidden')) { answerInvite(false); ev.preventDefault(); }
});
