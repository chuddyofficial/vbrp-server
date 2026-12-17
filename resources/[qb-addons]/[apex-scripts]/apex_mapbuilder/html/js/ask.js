/* ============================================================
   APEX MAPBUILDER v3, ask.js
   The built-in assistant, DOCKED IN THE PANEL as a fourth tab
   beside TOOL, OBJECT and SCENE.

   It started life as a modal and that was the wrong shape: an
   assistant you consult while building must not cover the thing
   you are building. In the panel you can ask, read the answer,
   click a suggested prop and watch the ghost appear in the world
   without anything closing.

   Everything factual is decided in client/ai.lua, which props
   really exist, which actions are permitted. This file paints the
   conversation and nothing else.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Ask = {};
    A.Ask = Ask;

    var CSS = [
        '#panel-ask{display:flex;flex-direction:column;min-height:0}',
        '.ask{display:flex;flex-direction:column;min-height:0;flex:1 1 auto}',
        '.ask-head{display:flex;align-items:center;gap:9px;height:38px;padding:0 var(--pad);',
        'background:rgb(var(--surface-2-rgb) / var(--panel-alpha));',
        'border-bottom:1px solid var(--line-1);border-radius:var(--r-4) var(--r-4) 0 0}',
        '.ask-ico{display:flex;align-items:center;justify-content:center;width:24px;height:24px;',
        'border-radius:var(--r-2);background:var(--brand-a10);color:var(--brand-400)}',
        '.ask-title{flex:1 1 auto;font-size:var(--fs-lg);color:var(--text-1)}',

        '.ask-lead{margin:0;padding:11px var(--pad) 0;font-size:12px;line-height:1.55;',
        'color:var(--text-3)}',

        '.ask-thread{flex:1 1 auto;min-height:120px;overflow-y:auto;',
        'display:flex;flex-direction:column;gap:12px;padding:12px var(--pad)}',
        '.ask-msg{display:flex;flex-direction:column;gap:7px;max-width:96%}',
        '.ask-msg.you{align-self:flex-end;align-items:flex-end}',
        '.ask-who{font-family:var(--mono);font-size:var(--fs-xs);',
        'letter-spacing:var(--track-label);color:var(--text-4)}',
        '.ask-body{padding:10px 12px;border-radius:var(--r-3);background:var(--surface-2);',
        'border:1px solid var(--line-1);font-size:12.5px;line-height:1.6;color:var(--text-2);',
        'white-space:pre-wrap;word-break:break-word}',
        '.ask-msg.you .ask-body{background:var(--brand-a10);border-color:var(--brand-a25);',
        'color:var(--text-1)}',
        '.ask-body.err{border-color:var(--danger);color:var(--text-1)}',
        '.ask-chips{display:flex;flex-wrap:wrap;gap:6px}',
        '.ask-empty{padding:22px 8px;text-align:center;color:var(--text-5);',
        'font-family:var(--mono);font-size:var(--fs-xs);letter-spacing:var(--track-label)}',

        '.ask-foot{flex:none;padding:10px var(--pad) 12px;border-top:1px solid var(--line-1);',
        'display:flex;flex-direction:column;gap:8px}',
        '.ask-bar{display:flex;gap:7px;align-items:stretch}',
        '.ask-in{flex:1 1 auto;min-width:0;height:var(--field-h);padding:0 10px;',
        'background:var(--surface-1);border:1px solid var(--line-2);border-radius:var(--r-2);',
        'color:var(--text-1);font-family:var(--font);font-size:12.5px}',
        '.ask-in:focus{outline:none;border-color:var(--brand);',
        'box-shadow:0 0 0 2px var(--brand-a25)}',
        '.ask-in::placeholder{color:var(--text-5)}',
        /* the send button must never shrink to an ellipsis */
        '.ask-bar .btn{flex:0 0 auto;white-space:nowrap}',
        '.ask-seed{display:flex;flex-wrap:wrap;gap:6px}',
        '.ask-dots::after{content:"";animation:askdots 1.2s steps(4,end) infinite}',
        '@keyframes askdots{0%{content:""}25%{content:"."}50%{content:".."}75%{content:"..."}}'
    ].join('');

    (function inject() {
        if (document.getElementById('mb2-ask-css')) { return; }
        var s = document.createElement('style');
        s.id = 'mb2-ask-css';
        s.textContent = CSS;
        (document.head || document.documentElement).appendChild(s);
    }());

    /* Openers, not filler: each is a question a real builder has, and each
       produces an answer that is demonstrably useful rather than generic. */
    var SEEDS = [
        'How do I move a whole street corner?',
        'Props for a police checkpoint?',
        'Why does APPLY do nothing?',
        'How do I light this at night?',
        'How do I send this map to another server?'
    ];

    var log = [];         /* the painted transcript */
    var busy = false;
    var refs = {};

    function scrollDown() {
        if (!refs.thread) { return; }
        (window.requestAnimationFrame || window.setTimeout)(function () {
            refs.thread.scrollTop = refs.thread.scrollHeight;
        }, 0);
    }

    function bubble(who, text, err) {
        return A.el('div', { cls: 'ask-msg' + (who === 'you' ? ' you' : '') }, [
            A.el('div', { cls: 'ask-who', text: who === 'you' ? 'YOU' : 'ASSISTANT' }),
            A.el('div', { cls: 'ask-body' + (err ? ' err' : ''), text: text })
        ]);
    }

    /* Each prop has already been checked against the real catalog by
       client/ai.lua, so every chip here is guaranteed to spawn. */
    function propChips(props) {
        if (!props || !props.length) { return null; }
        return A.el('div', { cls: 'ask-chips' }, props.map(function (p) {
            return A.chip(p.model, {
                icon: 'cube',
                title: (p.why ? p.why + '  ·  ' : '') + 'Arm PLACE with this prop',
                onClick: function () { A.send('mb:ai', { op: 'useProp', model: p.model }); }
            });
        }));
    }

    var ACT_ICON = { search: 'search', dialog: 'folder', command: 'command', tool: 'wand' };

    function actionChips(actions) {
        if (!actions || !actions.length) { return null; }
        return A.el('div', { cls: 'ask-chips' }, actions.map(function (a) {
            return A.chip(a.label, {
                icon: ACT_ICON[a.type] || 'wand',
                title: 'Do this now',
                onClick: function () { A.send('mb:ai', { op: 'do', kind: a.type, value: a.value }); }
            });
        }));
    }

    function paint() {
        if (!refs.thread) { return; }
        A.clear(refs.thread);

        if (!log.length && !busy) {
            refs.thread.appendChild(A.el('div', {
                cls: 'ask-empty', text: 'ASK ANYTHING ABOUT BUILDING THIS MAP'
            }));
        }
        log.forEach(function (m) {
            if (m.role === 'you') { refs.thread.appendChild(bubble('you', m.text)); return; }
            var msg = bubble('ai', m.text, m.error);
            var chips = propChips(m.props);
            if (chips) { msg.appendChild(chips); }
            var acts = actionChips(m.actions);
            if (acts) { msg.appendChild(acts); }
            refs.thread.appendChild(msg);
        });
        if (busy) {
            refs.thread.appendChild(A.el('div', { cls: 'ask-msg' }, [
                A.el('div', { cls: 'ask-who', text: 'ASSISTANT' }),
                A.el('div', { cls: 'ask-body ask-dots', text: 'Thinking' })
            ]));
        }
        if (refs.send) { refs.send.setDisabled(busy); }
        if (refs.seeds) { refs.seeds.classList.toggle('u-hidden', log.length > 0); }
        scrollDown();
    }

    function fire(preset) {
        var q = preset || (refs.input ? (refs.input.value || '').trim() : '');
        if (!q || busy) { return; }
        if (refs.input) { refs.input.value = ''; }
        A.send('mb:ai', { op: 'ask', question: q });
    }

    /* Rebuilt on a language change: every caption below is resolved when the
       panel is built, and shell.js announces its own rebuild with this event.
       Ask.build clears its host first, so running it again is safe. */
    A.on('shell:rebuilt', function () { Ask.build(); });

    Ask.build = function () {
        var host = A.$('#panel-ask');
        if (!host) { return; }
        A.clear(host);
        refs = {};

        refs.thread = A.el('div', { cls: 'ask-thread' });

        refs.input = A.el('input', {
            cls: 'ask-in',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off', maxlength: '400',
                placeholder: 'Ask about the editor, or what to build with…'
            }
        });
        refs.input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { e.preventDefault(); fire(); }
            if (e.key === 'Escape') { refs.input.blur(); }
            e.stopPropagation();
        });

        refs.send = A.btn({
            label: 'ASK', icon: 'zap', kind: 'primary',
            title: 'Send the question',
            onClick: function () { fire(); }
        });

        refs.seeds = A.el('div', { cls: 'ask-seed' }, SEEDS.map(function (q) {
            return A.chip(q, { title: 'Ask this', onClick: function () { fire(q); } });
        }));

        var reset = A.btn({
            icon: 'refresh', kind: 'quiet', cls: 'ibtn',
            title: 'Start a new conversation',
            onClick: function () { A.send('mb:ai', { op: 'reset' }); }
        });

        /* A way back. In SIMPLE the assistant replaces the panel, so without
           this there is no exit; in ADVANCED it returns to the tool page. */
        var back = A.btn({
            icon: 'x', kind: 'quiet', cls: 'ibtn',
            title: 'Close the assistant',
            onClick: function () {
                if (A.Shell && A.Shell.closeAsk) { A.Shell.closeAsk(); }
            }
        });

        host.appendChild(A.el('div', { cls: 'ask' }, [
            A.el('div', { cls: 'ask-head' }, [
                A.el('span', { cls: 'ask-ico', html: A.icon('wand', 15) }),
                A.el('span', { cls: 'ask-title u-disp', text: 'ASK' }),
                reset,
                back
            ]),
            A.el('p', {
                cls: 'ask-lead',
                text: 'Answers about this editor and about building maps. '
                    + 'Suggested props are checked against the catalog first. Click one to arm PLACE.'
            }),
            refs.thread,
            A.el('div', { cls: 'ask-foot' }, [
                A.el('div', { cls: 'ask-bar' }, [refs.input, refs.send]),
                refs.seeds
            ])
        ]));

        paint();
    };

    Ask.focus = function () {
        if (refs.input) { try { refs.input.focus(); } catch (e) { } }
    };

    /* One wire from Lua, four states. */
    A.on('ai', function (d) {
        if (!d) { return; }
        if (d.op === 'asking') {
            log.push({ role: 'you', text: d.question });
            busy = true;
            paint();
        } else if (d.op === 'answer') {
            busy = false;
            log.push({
                role: 'ai', text: d.answer || '',
                props: d.props || [], actions: d.actions || []
            });
            paint();
        } else if (d.op === 'error') {
            busy = false;
            log.push({ role: 'ai', text: d.error || 'Something went wrong.', error: true });
            paint();
        } else if (d.op === 'cleared') {
            log = [];
            busy = false;
            paint();
        }
    });

    Ask.init = function () { Ask.build(); };

}(window, document));
