(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var esc = VB.esc;
  var app = $('#app'), main = $('#main');
  var S = { tab: 'gangs', manage: false, gangs: [], max: {}, gang: null, target: null, auditGang: '', auditOffset: 0 };

  function call(action, payload) { return VB.post('call', { action: action, payload: payload || {} }); }
  function errText(r) {
    if (!r) return 'No response';
    var m = { forbidden: 'Not allowed', rate_limited: 'Slow down', reason_required: 'A reason (3+ characters) is required', bad_amount: 'Amount out of range',
      unknown_gang: 'Unknown gang', bad_grade: 'That grade does not exist', bad_op: 'Bad operation', bad_target: 'Bad target', player_not_online: 'Player must be online',
      unknown_citizen: 'Unknown citizen', no_change: 'Nothing to change', insufficient_funds: 'The gang account does not have enough',
      ledger_unavailable: 'qb-management is not running', gangmenu_unavailable: 'vbrp-gangmenu is not running', turf_unavailable: 'qb-gangs is not running or has no turf hook',
      unknown_turf: 'Unknown territory', gang_exists: 'A gang with that id already exists', bad_name: 'The id must be 3-24 characters: lower case letters, numbers and _, starting with a letter', bad_label: 'The gang name needs 3-40 characters', bad_grades: 'A gang needs 2 to 10 ranks', bad_grade_name: 'Every rank needs a name (2-24 characters)', duplicate_grade: 'Two ranks have the same name', need_boss: 'At least one rank must be a boss rank', bad_color: 'The colour must look like #3fa34d', grade_in_use: 'Players still hold a rank you are removing', has_members: 'The gang still has members', has_funds: 'The gang account is not empty', not_deletable: 'Only gangs created here can be deleted', confirm_mismatch: 'The confirmation does not match', busy: 'Another change to this is in progress', failed: 'The change failed', server_error: 'Server error (see console)' };
    return m[r.error] || r.error || 'Failed';
  }
  function gangLabel(name) {
    if (!name || name === 'none') return 'No gang';
    for (var i = 0; i < S.gangs.length; i++) if (S.gangs[i].name === name) return S.gangs[i].label;
    return name;
  }
  function gradesOf(name) { for (var i = 0; i < S.gangs.length; i++) if (S.gangs[i].name === name) return S.gangs[i].grades; return []; }
  function gangOpts(sel, withNone) {
    return (withNone ? '<option value="none">No gang (remove)</option>' : '') + S.gangs.map(function (g) {
      return '<option value="' + esc(g.name) + '"' + (g.name === sel ? ' selected' : '') + '>' + esc(g.label) + '</option>';
    }).join('');
  }
  function gradeOpts(gang, sel) {
    return gradesOf(gang).map(function (g) {
      return '<option value="' + g.level + '"' + (g.level === sel ? ' selected' : '') + '>' + esc(g.name) + ' (' + g.level + ')' + (g.isboss ? ' - boss' : '') + '</option>';
    }).join('');
  }
  function money(n) { return n === null || n === undefined ? 'n/a' : VB.fmt.cash(n); }

  // A reason-required dialog. readFn(panel) returns an object of values or null to keep the dialog open.
  function dialog(title, body, okLabel, danger, readFn) {
    var out = null;
    return VB.modal({ title: title, body: body + '<label class="vb-field"><span class="vb-label">Reason (required)</span><input class="vb-input" id="rsn" maxlength="120"></label>',
      actions: [{ label: 'Cancel', kind: 'ghost', value: false }, { label: okLabel || 'Apply', kind: danger ? 'danger' : 'primary', value: true, onClick: function (panel) {
        var reason = ($('#rsn', panel).value || '').trim();
        if (reason.length < 3) { $('#rsn', panel).focus(); return false; }
        var vals = readFn ? readFn(panel) : {};
        if (!vals) return false;
        vals.reason = reason; out = vals;
      } }] }).then(function (yes) { return yes ? out : null; });
  }
  function send(action, payload, doneMsg, after) {
    return call(action, payload).then(function (r) {
      if (r && r.ok) { VB.toast('success', 'Done', doneMsg || action); if (after) after(r); }
      else VB.toast('error', 'Failed', errText(r));
      return r;
    });
  }

  // ------------------------------------------------------------------ gangs
  function viewGangs() {
    if (S.gang) return viewGang(S.gang);
    main.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>';
    call('overview').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Unavailable</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      var warn = '';
      if (!r.ledgerUp) warn += '<span class="vb-badge vb-badge--red">qb-management off</span> ';
      if (!r.gangMenuUp) warn += '<span class="vb-badge vb-badge--red">vbrp-gangmenu off</span> ';
      if (!r.turfUp) warn += '<span class="vb-badge vb-badge--red">qb-gangs hook off</span> ';
      main.innerHTML = '<div class="ga-toolbar">' + warn + '<div class="vb-spacer"></div>' + (S.manage ? '<button class="vb-btn vb-btn--primary" id="newgang">New gang</button>' : '') + '</div><div class="ga-cards">' + r.gangs.map(function (g) {
        return '<button class="vb-card is-clickable ga-gang" data-gang="' + esc(g.name) + '"><div class="vb-card-title">' + esc(g.label) + '</div>' +
          '<div class="ga-line"><span class="vb-muted">Members</span><span>' + VB.fmt.num(g.members) + ' (' + VB.fmt.num(g.online) + ' online)</span></div>' +
          '<div class="ga-line"><span class="vb-muted">Account</span><span>' + esc(money(g.balance)) + '</span></div>' +
          '<div class="ga-line"><span class="vb-muted">Level</span><span>' + (g.level ? esc(g.level) + ' - ' + esc(g.title || '') : 'n/a') + '</span></div>' +
          '<div class="ga-line"><span class="vb-muted">Reputation</span><span>' + (g.rep === undefined || g.rep === null ? 'n/a' : VB.fmt.num(g.rep)) + '</span></div>' +
          '<div class="ga-line"><span class="vb-muted">Territories</span><span>' + VB.fmt.num(g.turfs) + '</span></div></button>';
      }).join('') + '</div>';
      main.querySelectorAll('.ga-gang').forEach(function (b) { b.onclick = function () { S.gang = b.dataset.gang; viewGangs(); }; });
      var ng = $('#newgang'); if (ng) ng.onclick = function () { gangEditor(null); };
    });
  }

  function viewGang(name) {
    main.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>';
    call('gang', { gang: name }).then(function (r) {
      if (!r || !r.ok) { S.gang = null; main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Could not load</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      var st = r.stats || {};
      var rows = r.members.map(function (m) {
        var gname = '';
        r.grades.forEach(function (g) { if (g.level === m.level) gname = g.name + (g.isboss ? ' (boss)' : ''); });
        return '<tr><td>' + esc(m.name) + (m.online ? ' <span class="vb-badge vb-badge--green">online ' + esc(m.id) + '</span>' : '') + '</td><td class="ga-mono">' + esc(m.cid) + '</td><td>' + esc(gname || m.level) +
          '</td><td><button class="vb-btn vb-btn--sm" data-set="' + esc(m.cid) + '" data-name="' + esc(m.name) + '" data-level="' + m.level + '">Change</button> ' +
          '<button class="vb-btn vb-btn--ghost vb-btn--sm" data-rm="' + esc(m.cid) + '" data-name="' + esc(m.name) + '">Remove</button></td></tr>';
      }).join('') || '<tr><td colspan="4" class="vb-muted">No members</td></tr>';
      var logs = r.logs.map(function (l) {
        return '<tr><td>' + esc(VB.fmt.time(l.t)) + '</td><td>' + esc(l.action) + '</td><td class="ga-mono">' + esc(l.citizenid || '') + '</td><td class="ga-detail ga-mono">' + esc(l.details || '') + '</td></tr>';
      }).join('') || '<tr><td colspan="4" class="vb-muted">No activity</td></tr>';
      main.innerHTML =
        '<div class="ga-toolbar"><button class="vb-btn vb-btn--ghost" id="back">All gangs</button><div class="vb-section-title" style="margin:0">' + esc(r.label) + '</div><div class="vb-spacer"></div>' + (S.manage ? '<button class="vb-btn" id="editgang">Edit gang</button><button class="vb-btn vb-btn--danger" id="delgang">Delete gang</button>' : '') + '<button class="vb-btn" id="aud">Audit log</button></div>' +
        '<div class="vb-grid vb-grid--4">' +
        '<div class="vb-stat"><span class="vb-stat__label">Account</span><span class="vb-stat__value is-gold">' + esc(money(r.balance)) + '</span><span class="vb-stat__sub">qb-management ledger</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Level</span><span class="vb-stat__value is-accent">' + (st.level ? esc(st.level) : 'n/a') + '</span><span class="vb-stat__sub">' + esc(st.title || '') + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Reputation</span><span class="vb-stat__value">' + (st.rep === undefined ? 'n/a' : VB.fmt.num(st.rep)) + '</span><span class="vb-stat__sub">' + (st.nextRep ? 'next level at ' + VB.fmt.num(st.nextRep) : 'max level') + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Territories</span><span class="vb-stat__value">' + r.turfs.length + '</span><span class="vb-stat__sub">' + esc(r.turfs.join(', ') || 'none') + '</span></div></div>' +
        '<div class="ga-forms">' +
        '<form class="vb-card ga-form" data-do="fund"><div class="vb-card-title">Gang account</div><select class="vb-select" name="op"><option value="deposit">Add money</option><option value="withdraw">Remove money</option></select>' +
        '<input class="vb-input" name="amount" type="number" min="1" max="' + esc(S.max.fund) + '" placeholder="Amount"><input class="vb-input" name="reason" maxlength="120" placeholder="Reason (required)"><div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Apply</button></div><div class="ga-msg"></div></form>' +
        '<form class="vb-card ga-form" data-do="rep"><div class="vb-card-title">Reputation</div><select class="vb-select" name="op"><option value="add">Add</option><option value="remove">Remove</option><option value="set">Set to</option></select>' +
        '<input class="vb-input" name="amount" type="number" min="0" placeholder="Amount (add/remove max ' + esc(S.max.rep) + ')"><input class="vb-input" name="reason" maxlength="120" placeholder="Reason (required)"><div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Apply</button></div><div class="ga-msg"></div></form>' +
        '<form class="vb-card ga-form" data-do="add"><div class="vb-card-title">Add a player to this gang</div><input class="vb-input" name="target" placeholder="Server id (online) or citizenid"><select class="vb-select" name="grade">' + gradeOpts(name, r.grades[0] && r.grades[0].level) + '</select>' +
        '<input class="vb-input" name="reason" maxlength="120" placeholder="Reason (required)"><div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Add</button></div><div class="ga-msg"></div></form></div>' +
        '<div class="vb-section-title" style="margin-top:18px">Members (' + r.members.length + ')</div><div class="vb-table-wrap ga-scroll"><table class="vb-table"><thead><tr><th>Name</th><th>Citizenid</th><th>Rank</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
        '<div class="vb-section-title" style="margin-top:18px">Recent gang activity</div><div class="vb-table-wrap ga-scroll"><table class="vb-table"><thead><tr><th>Time</th><th>Action</th><th>Citizen</th><th>Details</th></tr></thead><tbody>' + logs + '</tbody></table></div>';
      $('#back').onclick = function () { S.gang = null; viewGangs(); };
      $('#aud').onclick = function () { S.auditGang = name; S.auditOffset = 0; goTab('audit'); };
      var eg = $('#editgang'); if (eg) eg.onclick = function () { gangEditor(name); };
      var dg = $('#delgang'); if (dg) dg.onclick = function () { gangDelete(name, r.label); };
      main.querySelectorAll('form.ga-form').forEach(function (f) { f.onsubmit = function (e) { e.preventDefault(); gangForm(f, name, r); }; });
      main.querySelectorAll('[data-set]').forEach(function (b) { b.onclick = function () { changeMember(b.dataset.set, b.dataset.name, name, Number(b.dataset.level)); }; });
      main.querySelectorAll('[data-rm]').forEach(function (b) { b.onclick = function () { removeMember(b.dataset.rm, b.dataset.name, name); }; });
    });
  }

  function gangForm(f, name, r) {
    var kind = f.dataset.do, d = {}, msg = $('.ga-msg', f);
    new FormData(f).forEach(function (v, k) { d[k] = v; });
    function bad(t) { msg.className = 'ga-msg is-bad'; msg.textContent = t; }
    if (!d.reason || d.reason.trim().length < 3) return bad('Reason required (3+ characters).');
    var after = function () { viewGang(name); };
    if (kind === 'fund' || kind === 'rep') {
      var amt = Number(d.amount);
      if (!isFinite(amt) || amt !== Math.floor(amt) || amt < (d.op === 'set' ? 0 : 1)) return bad('Enter a whole amount.');
      var line = (kind === 'fund' ? (d.op === 'deposit' ? 'Add ' : 'Remove ') + VB.fmt.cash(amt) + (d.op === 'deposit' ? ' to ' : ' from ') + 'the account of ' : ({ add: 'Add ', remove: 'Remove ', set: 'Set to ' })[d.op] + VB.fmt.num(amt) + ' reputation for ') + r.label;
      VB.confirm('Confirm', esc(line), 'Apply', d.op === 'remove' || d.op === 'withdraw').then(function (yes) {
        if (yes) send(kind, { gang: name, op: d.op, amount: amt, reason: d.reason }, line, after);
      });
    } else if (kind === 'add') {
      if (!d.target || !d.target.trim()) return bad('Enter a server id or citizenid.');
      var grade = Number(d.grade);
      VB.confirm('Confirm', esc('Put ' + d.target.trim() + ' in ' + r.label + ' as grade ' + grade + '?'), 'Apply', false).then(function (yes) {
        if (yes) send('setmember', { target: d.target.trim(), gang: name, grade: grade, reason: d.reason }, 'Member added', after);
      });
    }
  }

  function changeMember(cid, nm, gang, level) {
    dialog('Change rank: ' + nm, '<label class="vb-field"><span class="vb-label">Gang</span><select class="vb-select" id="g">' + gangOpts(gang, true) + '</select></label>' +
      '<label class="vb-field"><span class="vb-label">Rank</span><select class="vb-select" id="gr">' + gradeOpts(gang, level) + '</select></label>', 'Apply', false, function (panel) {
      var g = $('#g', panel).value;
      return { gang: g, grade: g === 'none' ? 0 : Number($('#gr', panel).value) };
    }).then(function (v) {
      if (!v) return;
      send('setmember', { target: cid, gang: v.gang, grade: v.grade, reason: v.reason }, 'Rank changed', function () { if (S.tab === 'gangs') viewGangs(); else goTab(S.tab); });
    });
    var g = document.getElementById('g'), gr = document.getElementById('gr');
    if (g && gr) g.onchange = function () { gr.innerHTML = g.value === 'none' ? '<option value="0">-</option>' : gradeOpts(g.value, null); gr.disabled = g.value === 'none'; };
  }
  function removeMember(cid, nm, gang) {
    dialog('Remove ' + nm, '<div>Remove this player from ' + esc(gangLabel(gang)) + '? Their rank is cleared.</div>', 'Remove', true, null).then(function (v) {
      if (!v) return;
      send('setmember', { target: cid, gang: 'none', grade: 0, reason: v.reason }, 'Member removed', function () { if (S.tab === 'gangs') viewGangs(); else goTab(S.tab); });
    });
  }

  // ------------------------------------------------------------------ gang editor (Organizational Director / owner)
  function refreshGangs(after) {
    call('gangs_list').then(function (r) { if (r && r.ok) S.gangs = r.gangs; if (after) after(); });
  }
  function gradeRow(g, i, canRemove) {
    return '<div class="ga-gr" data-level="' + (g.level === undefined ? '' : g.level) + '"><span class="vb-muted ga-gr-n">' + i + '</span>' +
      '<input class="vb-input ga-gr-name" maxlength="24" value="' + esc(g.name || '') + '" placeholder="Rank name">' +
      '<label class="ga-gr-boss"><input type="checkbox" class="ga-gr-isboss"' + (g.isboss ? ' checked' : '') + '> Boss</label>' +
      (g.members ? '<span class="vb-badge vb-badge--muted">' + esc(g.members) + ' in rank</span>' : '') +
      '<button type="button" class="vb-btn vb-btn--ghost vb-btn--sm ga-gr-del"' + (canRemove ? '' : ' disabled') + '>Remove</button></div>';
  }
  function gangEditor(name) {
    var isNew = !name;
    var open = function (def) {
      var grades = def.grades.length ? def.grades : [{ name: 'Recruit', isboss: false }, { name: 'Member', isboss: false }, { name: 'Boss', isboss: true }];
      var body = (isNew ? '<label class="vb-field"><span class="vb-label">Gang id (letters, numbers, _ - cannot change later)</span><input class="vb-input" id="gn" maxlength="24" placeholder="e.g. marabunta"></label>' : '') +
        '<label class="vb-field"><span class="vb-label">Gang name</span><input class="vb-input" id="gl" maxlength="40" value="' + esc(def.label || '') + '"></label>' +
        '<label class="vb-field"><span class="vb-label">Colour</span><input class="vb-input" id="gc" type="color" value="' + esc(def.color || '#3fa34d') + '"></label>' +
        '<div class="vb-label" style="margin-top:6px">Ranks (lowest first; ranks are numbered 0, 1, 2 ...)</div><div class="ga-grades" id="grs"></div>' +
        '<div class="ga-toolbar"><button type="button" class="vb-btn vb-btn--sm" id="gadd">Add a rank at the top</button></div>' +
        (isNew ? '<label class="ga-gr-boss"><input type="checkbox" id="gt" checked> Takes part in territory wars and drug running</label>' : '');
      var dlg = dialog(isNew ? 'New gang' : 'Edit ' + (def.label || name), body, isNew ? 'Create gang' : 'Save changes', false, function (panel) {
        var rows = panel.querySelectorAll('.ga-gr'), list = [];
        rows.forEach(function (r) { list.push({ name: $('.ga-gr-name', r).value.trim(), isboss: $('.ga-gr-isboss', r).checked }); });
        var out = { label: $('#gl', panel).value.trim(), color: $('#gc', panel).value, grades: list };
        if (isNew) { out.name = $('#gn', panel).value.trim().toLowerCase(); out.turf = $('#gt', panel).checked; }
        if (!out.label || out.label.length < 3) { VB.toast('error', 'Gang name', 'Enter a name (3+ characters)'); return null; }
        if (isNew && !/^[a-z][a-z0-9_]{2,23}$/.test(out.name)) { VB.toast('error', 'Gang id', errText({ error: 'bad_name' })); return null; }
        for (var i = 0; i < list.length; i++) if (list[i].name.length < 2) { VB.toast('error', 'Ranks', 'Every rank needs a name'); return null; }
        if (!list.some(function (g) { return g.isboss; })) { VB.toast('error', 'Ranks', 'Tick Boss on at least one rank'); return null; }
        return out;
      });
      var panel = dlg.panel, box = $('#grs', panel);
      function renumber() {
        var rows = box.querySelectorAll('.ga-gr');
        rows.forEach(function (r, i) {
          $('.ga-gr-n', r).textContent = i;
          var held = r.querySelector('.vb-badge');
          var del = $('.ga-gr-del', r);
          del.disabled = !(i === rows.length - 1 && rows.length > 2 && !held);
        });
      }
      function wire(r) {
        $('.ga-gr-del', r).onclick = function () { r.parentNode.removeChild(r); renumber(); };
      }
      grades.forEach(function (g, i) {
        var d = document.createElement('div'); d.innerHTML = gradeRow(g, i, false); var r = d.firstChild; box.appendChild(r); wire(r);
      });
      renumber();
      $('#gadd', panel).onclick = function () {
        if (box.querySelectorAll('.ga-gr').length >= 10) return VB.toast('error', 'Ranks', 'A gang can have at most 10 ranks');
        var d = document.createElement('div'); d.innerHTML = gradeRow({ name: '', isboss: false }, box.querySelectorAll('.ga-gr').length, true); var r = d.firstChild; box.appendChild(r); wire(r); renumber();
      };
      dlg.then(function (v) {
        if (!v) return;
        var payload = { label: v.label, color: v.color, grades: v.grades, reason: v.reason };
        if (isNew) { payload.name = v.name; payload.turf = v.turf; } else payload.gang = name;
        send(isNew ? 'gang_create' : 'gang_edit', payload, isNew ? 'Gang created' : 'Gang updated', function () {
          refreshGangs(function () { if (isNew) { S.gang = null; } viewGangs(); });
        });
      });
    };
    if (isNew) return open({ label: '', color: '#3fa34d', grades: [] });
    call('gang_def', { gang: name }).then(function (r) {
      if (!r || !r.ok) return VB.toast('error', 'Gang', errText(r));
      open({ label: r.label, color: r.color, grades: r.grades.map(function (g) { return { name: g.name, isboss: g.isboss, level: g.level, members: g.members }; }) });
    });
  }
  function gangDelete(name, label) {
    dialog('Delete ' + label, '<div>This removes the gang. Only gangs created in this menu can be deleted, and only with no members and an empty account.</div>' +
      '<label class="vb-field"><span class="vb-label">Type the gang id (' + esc(name) + ') to confirm</span><input class="vb-input" id="cf" maxlength="24"></label>', 'Delete gang', true, function (panel) {
      var c = $('#cf', panel).value.trim();
      if (c !== name) { VB.toast('error', 'Confirm', 'Type ' + name + ' to confirm'); return null; }
      return { confirm: c };
    }).then(function (v) {
      if (!v) return;
      send('gang_delete', { gang: name, confirm: v.confirm, reason: v.reason }, 'Gang deleted', function () { S.gang = null; refreshGangs(viewGangs); });
    });
  }

  // ------------------------------------------------------------------ players
  function viewPlayers() {
    main.innerHTML = '<div class="ga-split"><div><div class="ga-toolbar"><input class="vb-input vb-input--search" id="q" placeholder="Name, id or citizenid" style="flex:1"><button class="vb-btn" id="go">Find</button></div>' +
      '<div class="ga-list" id="plist"><div class="vb-skeleton" style="height:40px"></div></div></div><div id="pbox"><div class="vb-empty"><div class="vb-empty__title">Select a player</div><div>Pick someone online or search by name or citizenid.</div></div></div></div>';
    $('#go').onclick = doFind;
    $('#q').addEventListener('keydown', function (e) { if (e.key === 'Enter') doFind(); });
    call('players').then(function (r) { if (r && r.ok) renderList(r.players.map(function (p) { return { cid: p.cid, name: p.name, id: p.id, online: true, gang: p.gang, grade: p.grade }; })); });
  }
  var found = {};
  function renderList(rows) {
    var el = $('#plist'); if (!el) return;
    found = {}; rows.forEach(function (p) { found[p.cid] = p; });
    if (!rows.length) { el.innerHTML = '<div class="vb-empty"><div>No results</div></div>'; return; }
    el.innerHTML = rows.map(function (p) {
      return '<button class="vb-card is-clickable ga-person' + (S.target === p.cid ? ' is-active' : '') + '" data-cid="' + esc(p.cid) + '"><span>' + esc(p.name) +
        (p.id ? ' <span class="vb-badge vb-badge--muted">' + esc(p.id) + '</span>' : '') + '</span><span class="vb-muted">' + esc(gangLabel(p.gang)) + '</span></button>';
    }).join('');
    el.querySelectorAll('.ga-person').forEach(function (b) { b.onclick = function () { S.target = b.dataset.cid; renderPlayer(found[S.target]); el.querySelectorAll('.ga-person').forEach(function (x) { x.classList.toggle('is-active', x === b); }); }; });
  }
  function doFind() {
    var q = $('#q').value.trim(); if (!q) return;
    call('find', { q: q }).then(function (r) { if (r && r.ok) renderList(r.results); else VB.toast('error', 'Search', errText(r)); });
  }
  function renderPlayer(p) {
    var box = $('#pbox'); if (!box || !p) return;
    box.innerHTML = '<div class="vb-card"><div class="vb-card-title">' + esc(p.name) + '</div><div class="ga-mono">' + esc(p.cid) + (p.online ? ' - online (' + esc(p.id) + ')' : ' - offline') + '</div>' +
      '<div style="margin:8px 0">Current: <b>' + esc(gangLabel(p.gang)) + '</b>' + (p.gang && p.gang !== 'none' && p.grade ? ' - ' + esc(p.grade) : '') + '</div>' +
      '<div class="ga-toolbar"><button class="vb-btn vb-btn--primary" id="pset">Set gang and rank</button>' + (p.gang && p.gang !== 'none' ? '<button class="vb-btn" id="prm">Remove from gang</button>' : '') + '</div></div>';
    $('#pset').onclick = function () {
      var g0 = p.gang && p.gang !== 'none' ? p.gang : (S.gangs[0] && S.gangs[0].name);
      dialog('Set gang: ' + p.name, '<label class="vb-field"><span class="vb-label">Gang</span><select class="vb-select" id="g">' + gangOpts(g0, true) + '</select></label>' +
        '<label class="vb-field"><span class="vb-label">Rank</span><select class="vb-select" id="gr">' + gradeOpts(g0, null) + '</select></label>', 'Apply', false, function (panel) {
        var g = $('#g', panel).value;
        return { gang: g, grade: g === 'none' ? 0 : Number($('#gr', panel).value) };
      }).then(function (v) {
        if (!v) return;
        send('setmember', { target: p.cid, gang: v.gang, grade: v.grade, reason: v.reason }, 'Updated', function () {
          p.gang = v.gang; p.grade = ''; call('find', { q: p.cid }).then(function (r) { if (r && r.ok && r.results[0]) { found[p.cid] = r.results[0]; renderPlayer(r.results[0]); } });
        });
      });
      var g = document.getElementById('g'), gr = document.getElementById('gr');
      if (g && gr) g.onchange = function () { gr.innerHTML = g.value === 'none' ? '<option value="0">-</option>' : gradeOpts(g.value, null); gr.disabled = g.value === 'none'; };
    };
    var rm = $('#prm');
    if (rm) rm.onclick = function () {
      dialog('Remove ' + p.name, '<div>Remove this player from ' + esc(gangLabel(p.gang)) + '?</div>', 'Remove', true, null).then(function (v) {
        if (!v) return;
        send('setmember', { target: p.cid, gang: 'none', grade: 0, reason: v.reason }, 'Removed', function () {
          call('find', { q: p.cid }).then(function (r) { if (r && r.ok && r.results[0]) { found[p.cid] = r.results[0]; renderPlayer(r.results[0]); } });
        });
      });
    };
  }

  // ------------------------------------------------------------------ territories
  function viewTurfs() {
    main.innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
    call('turfs').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Unavailable</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      var rows = r.turfs.map(function (t) {
        var cap = t.capturing ? '<span class="vb-badge vb-badge--cyan">' + esc(gangLabel(t.capturing.gang)) + ' ' + Math.round(t.capturing.seconds) + '/' + Math.round(t.capturing.total) + 's</span>' : '<span class="vb-muted">-</span>';
        return '<tr><td>' + esc(t.name) + '</td><td>' + esc(gangLabel(t.owner)) + '</td><td>' + cap + '</td><td><button class="vb-btn vb-btn--sm" data-turf="' + esc(t.name) + '" data-owner="' + esc(t.owner) + '">Set owner</button></td></tr>';
      }).join('');
      main.innerHTML = '<div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Territory</th><th>Owner</th><th>Capture in progress</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>';
      main.querySelectorAll('[data-turf]').forEach(function (b) {
        b.onclick = function () {
          dialog('Set owner: ' + b.dataset.turf, '<label class="vb-field"><span class="vb-label">New owner</span><select class="vb-select" id="o">' + gangOpts(b.dataset.owner, true).replace('No gang (remove)', 'Nobody (unowned)') + '</select></label>', 'Apply', false, function (panel) {
            return { owner: $('#o', panel).value };
          }).then(function (v) { if (v) send('turf', { turf: b.dataset.turf, owner: v.owner, reason: v.reason }, 'Territory updated', viewTurfs); });
        };
      });
    });
  }

  // ------------------------------------------------------------------ audit
  function viewAudit() {
    main.innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
    call('audit', { gang: S.auditGang, offset: S.auditOffset }).then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Unavailable</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      var rows = r.rows.map(function (a) {
        return '<tr><td>' + esc(VB.fmt.time(a.t)) + '</td><td>' + esc(a.actor) + '</td><td>' + esc(a.action) + '</td><td>' + esc(a.gang ? gangLabel(a.gang) : '') + '</td><td class="ga-mono">' + esc(a.target || '') + '</td><td class="ga-detail ga-mono">' + esc(a.detail || '') + '</td></tr>';
      }).join('') || '<tr><td colspan="6" class="vb-muted">Nothing logged</td></tr>';
      main.innerHTML = '<div class="ga-toolbar"><select class="vb-select" id="ag"><option value="">All gangs</option>' + gangOpts(S.auditGang, false) + '</select>' +
        '<button class="vb-btn" id="prev"' + (S.auditOffset <= 0 ? ' disabled' : '') + '>Newer</button><button class="vb-btn" id="next"' + (r.rows.length < r.limit ? ' disabled' : '') + '>Older</button></div>' +
        '<div class="vb-table-wrap ga-scroll"><table class="vb-table"><thead><tr><th>Time</th><th>Staff</th><th>Action</th><th>Gang</th><th>Target</th><th>Detail</th></tr></thead><tbody>' + rows + '</tbody></table></div>';
      $('#ag').value = S.auditGang;
      $('#ag').onchange = function () { S.auditGang = this.value; S.auditOffset = 0; viewAudit(); };
      $('#prev').onclick = function () { S.auditOffset = Math.max(0, S.auditOffset - r.limit); viewAudit(); };
      $('#next').onclick = function () { S.auditOffset += r.limit; viewAudit(); };
    });
  }

  // ------------------------------------------------------------------ shell
  function goTab(t) {
    S.tab = t;
    document.querySelectorAll('#nav .vb-nav-item').forEach(function (b) { b.classList.toggle('is-active', b.dataset.tab === t); });
    ({ gangs: viewGangs, players: viewPlayers, turfs: viewTurfs, audit: viewAudit })[t]();
  }
  $('#nav').addEventListener('click', function (e) { var b = e.target.closest('.vb-nav-item'); if (b) { if (b.dataset.tab === 'gangs') S.gang = null; goTab(b.dataset.tab); } });
  function closeUI() { app.hidden = true; VB.post('close', {}); }
  $('#btn-close').onclick = closeUI;
  VB.onEscape(closeUI);
  VB.onMessage('open', function (d) {
    S.gangs = d.gangs || []; S.manage = !!d.manage; S.max = d.max || {}; S.gang = null; S.target = null; S.auditGang = ''; S.auditOffset = 0;
    app.hidden = false; goTab('gangs');
  });
  VB.onMessage('close', function () { app.hidden = true; });
})();
