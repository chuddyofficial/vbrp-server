/* ============================================================
   APEX HEIST CREATOR v1, ai.js
   Global `A.AI`: the AI DESIGNER page of the right column, registered
   with the editor as the `ai` section.
     DESIGN FROM WHAT IS AROUND ME   mode auto
     DESIGN FROM A DESCRIPTION       mode design (textarea)
     BALANCE THIS HEIST              mode balance (needs stages)
     ASK                             mode ask (chat with action chips)
   Every answer is validated in Lua before it reaches this page; this
   file paints requests, answers and the APPLY buttons and nothing else.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var AI = {};
    A.AI = AI;

    var reqN = 0;
    var pending = null;          /* { id, mode, since, timer } */
    var history = [];            /* last results, newest first, max 5 */
    var chat = [];               /* ask transcript: { role, content, actions } */
    var lastPrompt = '';
    var refs = {};
    var HIST_MAX = 5;

    /* ==========================================================
       1. HELPERS
       ========================================================== */

    function draft() { return A.state.draft || null; }
    function enabled() { var c = A.state.config || {}; return !!(c.ai && c.ai.enabled); }
    function providerName() { var c = A.state.config || {}; return (c.ai && c.ai.provider) || 'gemini'; }

    function rerender() { if (A.Editor && (A.state.section || '') === 'ai') { A.Editor.render(); } }

    function request(mode, prompt, useDraft, hist) {
        if (!enabled()) { A.toast('The AI designer is disabled in config.lua.', 'warn'); return; }
        if (pending) { A.toast('The AI is still working on the previous request.', 'info'); return; }
        reqN += 1;
        var id = 'ai_' + Date.now().toString(36) + '_' + reqN;
        pending = { id: id, mode: mode, since: Date.now(), timer: 0 };
        pending.timer = setInterval(paintElapsed, 500);
        A.send('hc:ai', { requestId: id, mode: mode, prompt: prompt || '', useDraft: !!useDraft, history: hist || [] });
        rerender();
    }

    function stopPending() {
        if (!pending) { return; }
        clearInterval(pending.timer);
        pending = null;
    }

    function paintElapsed() {
        if (!pending || !refs.elapsed) { return; }
        refs.elapsed.textContent = Math.floor((Date.now() - pending.since) / 1000) + 's';
    }

    function pushHistory(entry) {
        history.unshift(entry);
        if (history.length > HIST_MAX) { history.length = HIST_MAX; }
    }

    var MODE_LABEL = { auto: 'Design from the surroundings', design: 'Design from a description', balance: 'Balance', stage: 'Stage', ask: 'Ask' };

    /* ==========================================================
       2. ANSWER RENDERERS
       ========================================================== */

    function warningsList(list) {
        if (!list || !list.length) { return null; }
        return A.el('div', { cls: 'ai-warns' }, list.map(function (w) {
            return A.el('div', { cls: 'ai-warn' }, [
                A.el('span', { cls: 'ai-warn-i', html: A.icon('warn', 12) }),
                A.el('span', { cls: 'ai-warn-t', text: String(w), raw: true })
            ]);
        }));
    }

    function stageLine(st, i) {
        var def = A.hc.type(st.type) || {};
        return A.el('div', { cls: 'ai-stage' }, [
            A.el('span', { cls: 'ai-stage-n u-mono', text: String(i + 1), raw: true }),
            A.el('span', { cls: 'ai-stage-i', html: A.icon(def.icon || 'layers', 13) }),
            A.el('span', { cls: 'ai-stage-l', text: st.label || def.label || st.type, raw: true }),
            A.el('span', { cls: 'ai-stage-t u-mono', text: def.label || st.type, raw: !def.label }),
            st.optional ? A.chip('OPT', { kind: 'info' }) : null
        ]);
    }

    function designCard(entry) {
        var r = entry.result || {};
        var bp = r.blueprint || {};
        var stages = bp.stages || [];
        var pay = A.hc.payout(bp);
        var applied = entry.applied;
        return A.el('div', { cls: 'ai-res' }, [
            A.el('div', { cls: 'ai-res-h' }, [
                A.el('span', { cls: 'ai-res-i', html: A.icon(A.hc.icon(bp), 16), style: { color: A.hc.catColor(bp.category) } }),
                A.el('div', { cls: 'ai-res-c' }, [
                    A.el('div', { cls: 'ai-res-n', text: bp.name || 'Untitled', raw: true }),
                    A.el('div', { cls: 'ai-res-m u-mono', text: A.t(A.hc.cat(bp.category).label) + '  ·  ' + A.tf('%s stages', stages.length) + (pay[1] > 0 ? '  ·  ' + A.fmt.money(pay[0]) + ' .. ' + A.fmt.money(pay[1]) : ''), raw: true })
                ]),
                A.dots({ value: bp.difficulty || 1, readonly: true, cls: 'sm' })
            ]),
            bp.description ? A.el('p', { cls: 'ai-res-d', text: bp.description, raw: true }) : null,
            stages.length ? A.el('div', { cls: 'ai-stages' }, stages.map(stageLine)) : A.empty('No stages in this proposal', 'layers'),
            warningsList(r.warnings),
            r.notes ? A.el('p', { cls: 'ai-notes', text: r.notes, raw: true }) : null,
            applied ? A.chip(applied === 'replace' ? 'REPLACED THE DRAFT' : 'ADDED TO THE DRAFT', { kind: 'info', icon: 'check' }) : A.el('div', { cls: 'ai-acts' }, [
                A.btn({
                    label: 'REPLACE DRAFT', icon: 'refresh', kind: 'primary', cls: 'grow',
                    title: 'Throw the current draft away and use this proposal',
                    onClick: function () { applyHow(entry, 'replace'); }
                }),
                A.btn({
                    label: 'ADD STAGES', icon: 'plus', kind: 'ghost', cls: 'grow',
                    title: 'Keep the draft, append these stages',
                    onClick: function () { applyHow(entry, 'merge'); }
                })
            ])
        ]);
    }

    function balanceCard(entry) {
        var r = entry.result || {};
        var changes = r.changes || [];
        return A.el('div', { cls: 'ai-res' }, [
            A.el('div', { cls: 'ai-res-h' }, [
                A.el('span', { cls: 'ai-res-i', html: A.icon('sliders', 16) }),
                A.el('div', { cls: 'ai-res-c' }, [
                    A.el('div', { cls: 'ai-res-n', text: A.tf('%s changes proposed', changes.length), raw: true }),
                    A.el('div', { cls: 'ai-res-m u-mono', text: 'BALANCE' })
                ])
            ]),
            changes.length ? A.el('div', { cls: 'ai-changes' }, changes.map(function (c) {
                return A.el('div', { cls: 'ai-change' }, [
                    A.el('div', { cls: 'ai-change-p u-mono', text: String(c.path || ''), raw: true }),
                    A.el('div', { cls: 'ai-change-v u-mono' }, [
                        A.el('span', { cls: 'from', text: String(c.from === undefined ? '' : c.from), raw: true }),
                        A.el('span', { cls: 'arrow', html: A.icon('chevron-right', 11) }),
                        A.el('span', { cls: 'to', text: String(c.to === undefined ? '' : c.to), raw: true })
                    ]),
                    c.why ? A.el('div', { cls: 'ai-change-w', text: String(c.why), raw: true }) : null
                ]);
            })) : A.note({ kind: 'ok', text: 'The AI found nothing to change. The heist reads balanced.' }),
            r.notes ? A.el('p', { cls: 'ai-notes', text: r.notes, raw: true }) : null,
            entry.applied ? A.chip('APPLIED', { kind: 'info', icon: 'check' }) : (changes.length ? A.el('div', { cls: 'ai-acts' }, [
                A.btn({ label: 'APPLY CHANGES', icon: 'check', kind: 'primary', cls: 'grow', onClick: function () { applyHow(entry, 'replace'); } })
            ]) : null)
        ]);
    }

    function stageCard(entry) {
        var r = entry.result || {};
        var st = r.stage || {};
        var def = A.hc.type(st.type) || {};
        var bp = draft();
        var sel = bp ? A.hc.stage(bp, A.state.selected) : null;
        return A.el('div', { cls: 'ai-res' }, [
            A.el('div', { cls: 'ai-res-h' }, [
                A.el('span', { cls: 'ai-res-i', html: A.icon(def.icon || 'layers', 16) }),
                A.el('div', { cls: 'ai-res-c' }, [
                    A.el('div', { cls: 'ai-res-n', text: st.label || def.label || 'Stage', raw: true }),
                    A.el('div', { cls: 'ai-res-m u-mono', text: def.label || st.type || '', raw: true })
                ])
            ]),
            st.hint ? A.el('p', { cls: 'ai-res-d', text: st.hint, raw: true }) : null,
            r.notes ? A.el('p', { cls: 'ai-notes', text: r.notes, raw: true }) : null,
            entry.applied ? A.chip('INSERTED', { kind: 'info', icon: 'check' }) : A.el('div', { cls: 'ai-acts' }, [
                A.btn({
                    label: sel ? A.tf('INSERT AFTER STAGE %s', A.hc.stageIndex(bp, sel.id) + 1) : 'APPEND STAGE', icon: 'plus', kind: 'primary', cls: 'grow', raw: true,
                    onClick: function () { applyHow(entry, 'stage', sel ? sel.id : ''); }
                })
            ])
        ]);
    }

    function errorCard(entry) {
        return A.note({ kind: 'danger', title: MODE_LABEL[entry.mode] || entry.mode, text: (entry.result && entry.result.error) || 'The AI did not answer.' });
    }

    function resultCard(entry) {
        if (!entry.ok) { return errorCard(entry); }
        if (entry.mode === 'design' || entry.mode === 'auto') { return designCard(entry); }
        if (entry.mode === 'balance') { return balanceCard(entry); }
        if (entry.mode === 'stage') { return stageCard(entry); }
        return null;
    }

    function applyHow(entry, how, stageAfter) {
        var payload = { requestId: entry.id, how: how };
        if (how === 'stage') { payload.stageAfter = stageAfter || ''; }
        var go = function () {
            A.send('hc:aiApply', payload).then(function () {
                entry.applied = how;
                A.toast(how === 'replace' ? 'The draft was replaced. Check every point in STAGES.' : (how === 'merge' ? 'Stages added to the draft.' : 'Stage inserted.'), 'success');
                rerender();
                if (A.Shell) { A.Shell.setSection('stages'); }
            });
        };
        if (how === 'replace' && draft() && (draft().stages || []).length && entry.mode !== 'balance') {
            A.confirm('Replace the draft', 'The current stages are thrown away and replaced by the proposal. Continue?', { ok: 'Replace', danger: true }).then(function (yes) { if (yes) { go(); } });
        } else { go(); }
    }

    /* ==========================================================
       3. THE PAGE
       ========================================================== */

    var ACT_ICON = { section: 'chevron-right', template: 'folder', stageType: 'plus' };

    function chatBubble(m) {
        var node = A.el('div', { cls: 'ask-msg' + (m.role === 'user' ? ' you' : '') }, [
            A.el('div', { cls: 'ask-who', text: m.role === 'user' ? 'YOU' : 'AI' }),
            A.el('div', { cls: 'ask-body' + (m.error ? ' err' : ''), text: m.content || '', raw: true })
        ]);
        if (m.actions && m.actions.length) {
            node.appendChild(A.el('div', { cls: 'ask-chips' }, m.actions.map(function (a) {
                return A.chip(a.label || a.value || a.type, {
                    raw: true, icon: ACT_ICON[a.type] || 'wand', title: 'Do this now',
                    onClick: function () { runAction(a); }
                });
            })));
        }
        return node;
    }

    function runAction(a) {
        if (!a) { return; }
        if (a.type === 'section' && A.Shell) { A.Shell.setSection(String(a.value)); }
        else if (a.type === 'template') {
            A.send('hc:template', { id: String(a.value), at: 'player' });
            if (A.Shell) { A.Shell.setSection('stages'); }
        }
        else if (a.type === 'stageType' && A.Editor) { A.Editor.addStage(String(a.value)); }
    }

    function build(root, bp) {
        refs = {};
        if (!enabled()) {
            root.appendChild(A.blocked({
                icon: 'robot', title: 'AI designer is off',
                text: 'Set Config.ai.enabled = true in config.lua and add a key with `set apex_heistcreator_ai_key "..."` in server.cfg.'
            }));
            return;
        }

        /* surroundings */
        var scan = A.state.aiScan || null;
        var scanChips = [];
        if (scan) {
            [['objects', '%s objects', 'cube'], ['atms', '%s ATMs', 'atm'], ['tills', '%s tills', 'store'], ['safes', '%s safes', 'safe'], ['vaultDoors', '%s vault doors', 'vault'], ['doors', '%s doors', 'door']].forEach(function (k) {
                var n = Number(scan[k[0]]) || 0;
                if (n > 0) { scanChips.push(A.chip(A.tf(k[1], n), { raw: true, icon: k[2] })); }
            });
            (scan.known || []).slice(0, 3).forEach(function (g) {
                scanChips.push(A.chip((g.name || g.id) + (g.dist !== undefined ? '  ' + Math.round(g.dist) + 'm' : ''), { raw: true, icon: 'pin', kind: 'info' }));
            });
        }
        root.appendChild(A.card({
            title: 'Surroundings', icon: 'crosshair', key: 'ai-scan',
            tools: [A.ibtn({ icon: 'refresh', title: 'Rescan what is around you', onClick: function () { A.send('hc:aiScan', {}); A.toast('Scanning the surroundings.', 'info'); } })],
            body: [
                scanChips.length ? A.el('div', { cls: 'chips' }, scanChips) : A.el('div', { cls: 'ai-scan-empty' }, [
                    A.el('span', { cls: 'mbx-help', text: scan ? 'Nothing recognisable nearby. Walk into a bank, a store or a vault and rescan.' : 'What the designer can see around you: ATMs, tills, safes, vault doors, doors. Press the arrow to scan.' })
                ])
            ]
        }));

        /* three big actions */
        var hasStages = !!(bp && (bp.stages || []).length);
        var desc = A.textarea({
            value: lastPrompt, rows: 3, maxlength: 400,
            placeholder: 'A three stage jewellery job: cut the cameras, smash two display cases, escape by boat.',
            onInput: function (v) { lastPrompt = v; },
            onChange: function (v) { lastPrompt = v; },
            enterSubmits: true,
            onEnter: function (v) { if (v.trim()) { request('design', v.trim(), false); } }
        });
        refs.desc = desc;

        root.appendChild(A.card({
            title: 'Design', icon: 'wand', key: 'ai-design', body: [
                withClick(A.el('button', { cls: 'ai-big', attrs: { type: 'button' }, title: 'The AI reads what is around you and proposes the heist that fits the place' }, [
                    A.el('span', { cls: 'ai-big-i', html: A.icon('crosshair', 20) }),
                    A.el('span', { cls: 'ai-big-c' }, [
                        A.el('span', { cls: 'ai-big-t', text: 'DESIGN FROM WHAT IS AROUND ME' }),
                        A.el('span', { cls: 'ai-big-s', text: 'Scans ATMs, tills, safes and doors near you and lays out the stages on them.' })
                    ])
                ]), function () { request('auto', '', false); }),
                A.el('div', { cls: 'ai-or u-mono', text: 'OR DESCRIBE IT' }),
                desc,
                A.btn({ label: 'GENERATE', icon: 'sparkles', kind: 'primary', cls: 'wide', title: 'Turn the description into a complete heist placed around you', onClick: function () {
                    var v = (refs.desc.getValue() || '').trim();
                    if (!v) { A.toast('Describe the heist first.', 'warn'); refs.desc.focus(); return; }
                    request('design', v, false);
                } }),
                A.el('div', { cls: 'ai-or u-mono', text: 'OR' }),
                withClick(A.el('button', { cls: 'ai-big' + (hasStages ? '' : ' disabled'), attrs: { type: 'button', disabled: hasStages ? null : 'disabled' }, title: hasStages ? 'Reviews rewards, cooldowns, difficulty and stage order' : 'Add stages first' }, [
                    A.el('span', { cls: 'ai-big-i', html: A.icon('sliders', 20) }),
                    A.el('span', { cls: 'ai-big-c' }, [
                        A.el('span', { cls: 'ai-big-t', text: 'BALANCE THIS HEIST' }),
                        A.el('span', { cls: 'ai-big-s', text: 'Checks the payout against the stages, the difficulty and the cooldowns, and proposes numbers.' })
                    ])
                ]), function () { if (hasStages) { request('balance', '', true); } }),
                A.el('div', { cls: 'ai-prov u-mono', text: A.tf('Provider: %s', providerName()), raw: true })
            ]
        }));

        /* pending */
        if (pending) {
            refs.elapsed = A.el('span', { cls: 'ai-pend-t u-mono', text: '0s', raw: true });
            root.appendChild(A.el('div', { cls: 'ai-pend' }, [
                A.el('span', { cls: 'ai-pend-bar' }),
                A.el('span', { cls: 'ai-pend-i', html: A.icon('robot', 14) }),
                A.el('span', { cls: 'ai-pend-l', text: pending.mode === 'ask' ? 'Thinking' : (pending.mode === 'balance' ? 'Balancing' : 'Designing') }),
                refs.elapsed,
                A.ibtn({ icon: 'x', title: 'Forget this request', onClick: function () { stopPending(); rerender(); } })
            ]));
            paintElapsed();
        }

        /* latest result */
        if (history.length) {
            var latest = history[0];
            var card = resultCard(latest);
            if (card) {
                root.appendChild(A.card({
                    title: 'Result', icon: 'sparkles', key: 'ai-result',
                    badge: MODE_LABEL[latest.mode] || latest.mode,
                    body: [card]
                }));
            }
        }

        /* ask */
        var thread = A.el('div', { cls: 'ask-thread' });
        if (!chat.length) {
            thread.appendChild(A.el('div', { cls: 'ask-empty u-mono', text: 'ASK ANYTHING ABOUT DESIGNING HEISTS' }));
        }
        chat.forEach(function (m) { thread.appendChild(chatBubble(m)); });
        if (pending && pending.mode === 'ask') {
            thread.appendChild(A.el('div', { cls: 'ask-msg' }, [
                A.el('div', { cls: 'ask-who', text: 'AI' }),
                A.el('div', { cls: 'ask-body ask-dots', text: 'Thinking' })
            ]));
        }
        var input = A.el('input', {
            cls: 'ask-in', attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', maxlength: '400', placeholder: A.t('How do I make a keypad with a random code?') }
        });
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { e.preventDefault(); ask(input); }
            else if (e.key === 'Escape') { input.blur(); }
            e.stopPropagation();
        });
        var send = A.btn({ label: 'ASK', icon: 'zap', kind: 'primary', title: 'Send the question', onClick: function () { ask(input); } });
        var seeds = A.el('div', { cls: 'ask-seed' }, [
            'How do I make a keypad with a random code?',
            'What does a Carry stage do?',
            'Which template fits a store?',
            'Why can I not go live?'
        ].map(function (q) { return A.chip(q, { title: 'Ask this', onClick: function () { input.value = q; ask(input); } }); }));
        root.appendChild(A.card({
            title: 'Ask', icon: 'help', key: 'ai-ask',
            tools: chat.length ? [A.ibtn({ icon: 'refresh', title: 'Start a new conversation', onClick: function () { chat = []; rerender(); } })] : null,
            body: [
                thread,
                A.el('div', { cls: 'ask-bar' }, [input, send]),
                chat.length ? null : seeds
            ]
        }));
        setTimeout(function () { thread.scrollTop = thread.scrollHeight; }, 0);

        /* history */
        if (history.length > 1) {
            root.appendChild(A.card({
                title: 'Previous results', icon: 'history', key: 'ai-history', open: false,
                badge: String(history.length - 1), rawBadge: true,
                body: history.slice(1).map(function (entry) {
                    var card = resultCard(entry);
                    return A.el('div', { cls: 'ai-hist' }, [
                        A.el('div', { cls: 'ai-hist-h u-mono', text: (MODE_LABEL[entry.mode] || entry.mode) + '  ·  ' + A.fmt.rel(entry.at), raw: true }),
                        card
                    ]);
                })
            }));
        }
    }

    function withClick(node, fn) { node.addEventListener('click', fn); return node; }

    function ask(input) {
        var q = (input.value || '').trim();
        if (!q) { return; }
        if (pending) { A.toast('The AI is still working on the previous request.', 'info'); return; }
        input.value = '';
        chat.push({ role: 'user', content: q });
        var hist = chat.slice(-8).map(function (m) { return { role: m.role, content: m.content }; });
        request('ask', q, true, hist);
    }

    /* ==========================================================
       4. PUSHES
       ========================================================== */

    A.on('nui:aiAnswer', function (d) {
        if (!d) { return; }
        var mode = d.mode || (pending && pending.id === d.requestId ? pending.mode : 'ask');
        if (pending && pending.id === d.requestId) { stopPending(); }
        else if (pending && !d.requestId) { stopPending(); }
        var result = d.result || {};
        var ok = d.ok !== false && !result.error;
        if (mode === 'ask') {
            chat.push({ role: 'assistant', content: ok ? (result.answer || '') : (result.error || A.t('The AI did not answer.')), actions: ok ? (result.actions || []) : [], error: !ok });
        } else {
            pushHistory({ id: d.requestId, mode: mode, ok: ok, result: result, at: Date.now() / 1000, applied: '' });
            if (!ok) { A.toast(result.error || 'The AI did not answer.', 'error'); }
            else { A.toast(mode === 'balance' ? 'Balance proposal ready.' : 'Proposal ready. Review it, then REPLACE or ADD.', 'success'); }
        }
        if ((A.state.section || '') !== 'ai' && ok && mode !== 'ask' && A.Shell) { A.Shell.setSection('ai'); }
        rerender();
    });

    A.on('nui:aiScan', function () { rerender(); });
    A.on('nui:close', function () { stopPending(); });

    AI.request = request;
    AI.history = function () { return history.slice(); };
    AI.pending = function () { return !!pending; };

    function boot() {
        if (A.Editor && A.Editor.register) { A.Editor.register('ai', build); }
    }
    AI.init = boot;
    if (A.Editor) { boot(); } else { A.on('core:ready', boot); }

}(window, document));
