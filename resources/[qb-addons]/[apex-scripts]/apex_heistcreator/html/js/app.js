/* ============================================================
   APEX HEIST CREATOR v1, app.js
   The router and the boot sequence.
   Owns: the window 'message' bridge (Lua -> UI), the state cache
   writes, body classes, module boot order, the crash guard and the
   browser DEV harness (?dev=1) that fabricates a full session so the
   page can be previewed outside the game.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) {
        console.error('[hc] core.js did not load, the UI cannot start');
        return;
    }

    var DEV = A.dev;
    var QS = (function () {
        var out = {};
        try {
            String(window.location.search || '').replace(/^\?/, '').split('&').forEach(function (kv) {
                if (!kv) { return; }
                var p = kv.split('=');
                out[decodeURIComponent(p[0])] = p.length > 1 ? decodeURIComponent(p[1]) : '1';
            });
        } catch (e) { /* nothing */ }
        return out;
    }());

    /* ==========================================================
       1. CRASH GUARD
       ========================================================== */

    var lastErr = { msg: '', t: 0 };
    function reportError(text, where) {
        var now = Date.now();
        text = String(text || 'Unknown error');
        if (text === lastErr.msg && now - lastErr.t < 4000) { return; }
        lastErr.msg = text; lastErr.t = now;
        A.toast(where ? text + '  (' + where + ')' : text, 'error');
    }
    window.onerror = function (msg, src, line, col, err) {
        var file = src ? String(src).split('/').pop() + ':' + (line || 0) : '';
        reportError((err && err.message) || msg, file);
        return false;
    };
    window.addEventListener('unhandledrejection', function (e) {
        var r = e && e.reason;
        reportError((r && r.message) || r || 'Promise rejected', '');
    });

    /* ==========================================================
       2. LUA -> UI ROUTER
       ========================================================== */

    var booted = false;
    var queue = [];
    var QUEUE_MAX = 240;

    function obj(v) { return (v && typeof v === 'object') ? v : {}; }

    function setMode(mode) {
        document.body.classList.toggle('mode-creator', mode !== 'hud');
        document.body.classList.toggle('mode-hud', mode === 'hud');
    }

    var HANDLERS = {
        open: function (d) {
            var had = A.lang();
            if (d.locale) { A.setDict(d.locale); }
            A.state.config = obj(d.config);
            A.state.items = obj(d.items);
            A.state.heists = Array.isArray(d.heists) ? d.heists : [];
            A.state.version = d.version || (A.state.config.version) || A.version;
            A.state.mode = d.mode === 'admin' ? 'admin' : 'creator';
            if (d.pos) { A.state.playerPos = d.pos; }
            if (d.prefs) { A.state.settings = Object.assign({}, A.state.settings, d.prefs); }
            A.loadTheme(A.state.config.theme);
            if (A.lang() !== had && A.Shell && A.Shell.rebuild) { A.Shell.rebuild(); }
            A.state.open = true;
            document.body.classList.remove('closed');
            document.body.classList.add('open');
            setMode('creator');
            if (document.activeElement && document.activeElement.blur) {
                try { document.activeElement.blur(); } catch (e) { /* detached */ }
            }
            A.setState('section', A.state.mode === 'admin' ? 'test' : (A.state.section || 'overview'));
            if (A.state.mode === 'admin') { A.send('hc:admin', { op: 'list' }); }
        },

        close: function () {
            A.state.open = false;
            A.keys.releaseAll();
            document.body.classList.add('closed');
            document.body.classList.remove('open', 'placing', 'freecam', 'hc-drag', 'hc-look');
            A.setState('placing', { active: false });
            A.setState('camera', { free: false });
        },

        boot: function () { requestReady(); },

        locale: function (d) {
            A.setDict(d);
            if (A.Shell && A.Shell.rebuild) { A.Shell.rebuild(); }
            A.emit('locale:changed', d);
        },

        state: function (d) {
            if (d.blueprint !== undefined) { A.setState('draft', d.blueprint || null); }
            if (d.selectedStage !== undefined) { A.setState('selected', d.selectedStage || ''); }
            if (d.dirty !== undefined) { A.setState('dirty', !!d.dirty); }
            if (d.placing !== undefined) {
                var p = obj(d.placing);
                /* rot is the locked angle of the placement ghost, -1 while it
                   still follows the camera. */
                A.setState('placing', {
                    active: !!p.active, what: p.what || '', stageId: p.stageId || '',
                    index: Number(p.index) || 0,
                    rot: (p.rot === undefined || p.rot === null) ? -1 : Number(p.rot)
                });
                document.body.classList.toggle('placing', !!p.active);
            }
            if (d.camera !== undefined) {
                var c = obj(d.camera);
                A.setState('camera', { free: !!c.free });
                document.body.classList.toggle('freecam', !!c.free);
            }
            if (d.preview !== undefined) {
                var pv = obj(d.preview);
                A.setState('preview', { stageId: pv.stageId || '', blip: pv.blip === true, outfit: pv.outfit === true });
            }
        },

        heistList: function (d) { A.setState('heists', Array.isArray(d.list) ? d.list : []); },
        heistData: function (d) { if (d.blueprint) { A.setState('draft', d.blueprint); } },
        saved: function (d) { A.toast(A.tf('Saved %s', d.name || ''), 'success'); },
        templates: function (d) { A.setState('templates', Array.isArray(d.list) ? d.list : []); },
        cursor: function (d) {
            A.state.cursor = { x: d.x || 0, y: d.y || 0, z: d.z || 0, dist: d.dist || 0, hit: !!d.hit, model: d.model || '', sx: d.sx || 0, sy: d.sy || 0 };
        },
        hover: function (d) { A.state.hover = { stageId: d.stageId || '', kind: d.kind || '' }; },
        adminData: function (d) { A.setState('admin', { active: d.active || [], cooldowns: d.cooldowns || {}, heat: d.heat || 0, stats: d.stats || {} }); },
        aiScan: function (d) { A.setState('aiScan', d); },
        toast: function (d) { A.toast(d.text || d.msg || '', d.kind || 'info'); },
        settings: function (d) {
            A.state.settings = Object.assign({}, A.state.settings, d);
            if (d.theme) { A.applyTheme(d.theme); }
        },
        focus: function (d) {
            /* HUD focus (the player clicks ABORT / INVITE) must not hand the
               pointer to the world capture layer: it is hidden for that. */
            var cap = A.$('#capture');
            if (cap) { cap.style.display = (d.on === false || d.hud === true) ? 'none' : ''; }
            document.body.classList.toggle('hud-focus', d.on === true && d.hud === true);
            window.__hcHudFocus = d.on === true && d.hud === true;
        },
        hud: function (d) { if (d.visible && !A.state.open) { setMode('hud'); } },
        result: function () { }
    };

    function route(action, data) {
        data = obj(data);
        var fn = HANDLERS[action];
        if (fn) {
            try { fn(data); } catch (e) { console.error(A.tag + ' router "' + action + '"', e); }
        }
        A.emit('nui:' + action, data);
    }
    A.route = route;

    /* Undo / redo live in Lua (the draft is its truth); the page only binds
       the keys and the palette entries. Typing in a field keeps the browser's
       own text undo. */
    if (A.commands && typeof A.commands.add === 'function') {
        A.commands.add({ id: 'edit.undo', label: 'Undo', group: 'Edit', icon: 'undo', keys: 'CTRL+Z', hint: 'Steps the heist back one edit',
            run: function () { if (A.isTyping && A.isTyping()) { return; } A.send('hc:undo', {}); } });
        A.commands.add({ id: 'edit.redo', label: 'Redo', group: 'Edit', icon: 'redo', keys: 'CTRL+Y', hint: 'Puts the undone edit back',
            run: function () { if (A.isTyping && A.isTyping()) { return; } A.send('hc:redo', {}); } });
        A.commands.add({ id: 'edit.redo2', label: 'Redo', group: 'Edit', icon: 'redo', keys: 'CTRL+SHIFT+Z', hint: 'Puts the undone edit back',
            run: function () { if (A.isTyping && A.isTyping()) { return; } A.send('hc:redo', {}); } });
    }

    window.addEventListener('message', function (e) {
        var d = e.data;
        if (typeof d === 'string') {
            try { d = JSON.parse(d); } catch (err) { return; }
        }
        if (!d || typeof d !== 'object' || typeof d.action !== 'string') { return; }
        if (!booted) {
            if (queue.length < QUEUE_MAX) { queue.push(d); }
            return;
        }
        route(d.action, d);
    });

    function flushQueue() {
        var pending = queue;
        queue = [];
        pending.forEach(function (d) { route(d.action, d); });
    }

    var readySent = false;
    function requestReady() {
        if (readySent) { return; }
        readySent = true;
        A.send('hc:ready', {});
    }

    /* ==========================================================
       3. BOOT
       ========================================================== */

    function safeInit(name, mod) {
        if (!mod || typeof mod.init !== 'function') { return false; }
        try { mod.init(); return true; }
        catch (e) {
            console.error(A.tag + ' A.' + name + '.init', e);
            A.toast(name + ' failed to start', 'error');
            return false;
        }
    }

    function boot() {
        safeInit('Shell', A.Shell);
        safeInit('Library', A.Library);
        safeInit('Editor', A.Editor);
        safeInit('AI', A.AI);
        safeInit('Dialogs', A.Dialogs);
        safeInit('Hud', A.Hud);
        safeInit('Minigames', A.Minigames);

        booted = true;
        A.App.ready = true;
        A.emit('app:ready', null);
        flushQueue();

        if (DEV) { devBoot(); } else { requestReady(); }
    }

    A.App = { ready: false, dev: DEV, route: route, query: QS };

    /* ==========================================================
       4. BROWSER DEV HARNESS (?dev=1), never reachable in game
       GetParentResourceName only exists inside CEF. Every hc:* callback
       is answered locally so the whole edit loop works in a browser:
       hc:edit echoes the blueprint back as `state`, hc:select selects,
       hc:place flips placing, and so on.
       ========================================================== */

    function devBoot() {
        var post = function (action, data) {
            data = data || {};
            data.action = action;
            window.postMessage(data, '*');
        };
        var P = function (x, y, z) { return { x: x, y: y, z: z }; };

        var CATS = [
            { id: 'bank', label: 'Bank', icon: 'bank', color: [31, 94, 255], sprite: 500 },
            { id: 'store', label: 'Store', icon: 'store', color: [52, 199, 123], sprite: 52 },
            { id: 'atm', label: 'ATM', icon: 'atm', color: [78, 156, 229], sprite: 108 },
            { id: 'jewelry', label: 'Jewellery', icon: 'jewelry', color: [166, 109, 240], sprite: 617 },
            { id: 'house', label: 'House', icon: 'house', color: [229, 169, 60], sprite: 40 },
            { id: 'truck', label: 'Armoured truck', icon: 'truck', color: [229, 86, 75], sprite: 67 },
            { id: 'vault', label: 'Vault', icon: 'vault', color: [31, 94, 255], sprite: 500 },
            { id: 'warehouse', label: 'Warehouse', icon: 'warehouse', color: [229, 169, 60], sprite: 473 },
            { id: 'casino', label: 'Casino', icon: 'casino', color: [166, 109, 240], sprite: 679 },
            { id: 'lab', label: 'Laboratory', icon: 'lab', color: [52, 199, 123], sprite: 499 },
            { id: 'pawn', label: 'Pawn shop', icon: 'pawn', color: [229, 169, 60], sprite: 59 },
            { id: 'yacht', label: 'Yacht', icon: 'yacht', color: [78, 156, 229], sprite: 455 },
            { id: 'train', label: 'Train', icon: 'train', color: [229, 86, 75], sprite: 795 },
            { id: 'custom', label: 'Custom', icon: 'flag', color: [244, 244, 245], sprite: 161 }
        ];
        var T = function (id, label, icon, np, mg, dur, item, extra, help, mgId, anim, itemName) {
            return { id: id, label: label, icon: icon, needsPoint: np, hasMinigame: mg, hasDuration: dur, hasItem: item, extra: extra, help: help, minigame: mgId || 'none', anim: anim || '', item: itemName || '' };
        };
        var TYPES = [
            T('lockpick', 'Lockpick', 'key', true, true, false, true, null, 'Pick a lock at the point. The lockpick minigame decides success.', 'lockpick', 'lockpick', 'lockpick'),
            T('hack', 'Hack', 'robot', true, true, false, true, null, 'Hack a terminal, a panel or the alarm. The hack minigame decides success.', 'hack', 'hack', 'laptop'),
            T('drill', 'Drill', 'drill', true, true, true, true, null, 'Drill through a lock or a deposit box. Keep the drill cool while the bar fills.', 'drill', 'drill', 'drill'),
            T('thermite', 'Thermite', 'fire', true, true, true, true, null, 'Burn through a fuse box or a gate. The pattern minigame decides success.', 'thermite', 'thermite', 'thermite'),
            T('cut', 'Cut', 'scissors', true, true, true, true, null, 'Cut wires, a fence or a chain. The wires minigame decides success.', 'wires', 'cut', 'boltcutter'),
            T('keypad', 'Keypad', 'keypad', true, true, false, false, 'keypad', 'Type a code. The code can be random per run and revealed by a Search stage, or fixed.', 'keypad', 'keypad'),
            T('safe', 'Safe', 'safe', true, true, false, false, null, 'Crack a safe by listening to the dial.', 'safe', 'safe'),
            T('grab', 'Grab loot', 'bag', true, false, true, false, 'prop', 'Take the loot at the point. Optionally spawns a loot prop that disappears when taken.', 'none', 'grab'),
            T('door', 'Door', 'door', true, false, false, false, 'door', 'Unlock, open or lock a real map door when this stage completes. Use PICK DOOR next to it.'),
            T('carry', 'Carry', 'bag', true, false, false, false, 'target', 'Pick up a heavy prop at the point and carry it to the target. Running and weapons are blocked while carrying.', 'none', 'carry'),
            T('deliver', 'Deliver', 'target', true, false, false, false, null, 'Hand the loot over at the point (a fence, a van, a drop).', 'none', 'deliver'),
            T('escape', 'Escape', 'flag', false, false, false, false, 'target', 'Reach the target zone, or get out of the area, before the heist counts as done.'),
            T('guards', 'Guards', 'shield', false, false, false, false, 'guards', 'Spawns armed guards when the stage starts. Completes when they are all down, or immediately when marked optional.'),
            T('cameras', 'Cameras', 'camera', false, false, false, false, 'cameras', 'CCTV cones that trip the alarm when they see a crew member. Active from this stage until a Disable alarm or Hack stage completes.'),
            T('vehicle', 'Getaway vehicle', 'car', false, false, false, false, 'vehicle', 'Spawns a getaway vehicle. Completes when a crew member gets in.'),
            T('wait', 'Hold position', 'timer', true, false, true, false, null, 'Stay at the point for the duration (a download, a timer, a lookout).'),
            T('search', 'Search', 'search', true, false, true, false, null, 'Search a desk, a body or a locker. Reveals the code of the next Keypad stage and rolls its loot.', 'none', 'search'),
            T('disable_alarm', 'Disable alarm', 'siren', true, true, false, true, null, 'Silences the alarm and the cameras for the rest of the heist when it succeeds.', 'wires', 'hack', 'electronickit'),
            T('holdup', 'Hold up a cashier', 'ped', true, false, true, false, 'npc', 'Point a gun at the cashier and keep it on them for the duration. Their hands go up, the till gets emptied into a bag and the bag comes over the counter; grab it to finish.', 'none', '', ''),
            T('register', 'Smash a till', 'cash', true, true, false, false, null, 'Rip the till off the counter, hurl it to the floor and pick the cash out of the wreck. Snaps to a real till when one stands at the point.', 'none', 'grab_till', ''),
        ];
        var ITEMS = {
            lockpick: 'Lockpick', advancedlockpick: 'Advanced Lockpick', drill: 'Drill', thermite: 'Thermite', laptop: 'Laptop',
            hackerdevice: 'Hacking Device', trojan_usb: 'Trojan USB', boltcutter: 'Bolt Cutter', c4: 'C4 Charge', electronickit: 'Electronic Kit',
            security_card_01: 'Security Card A', security_card_02: 'Security Card B', money: 'Cash', black_money: 'Dirty Money', goldbar: 'Gold Bar',
            diamond: 'Diamond', rolex: 'Rolex', goldchain: 'Gold Chain', markedbills: 'Marked Bills', painting: 'Painting', jewels: 'Jewels', heist_bag: 'Duffel Bag'
        };
        var config = {
            version: '1.0.0', command: 'heistcreator',
            theme: { accent: '#1F5EFF', surface: '#0A0A0B', radius: 8, alpha: 0.97 },
            creator: { camSpeed: 8, maxStages: 40, maxGuardsPerStage: 12, maxCamerasPerStage: 8, maxLootRows: 12 },
            ai: { enabled: true, provider: 'gemini' },
            minigames: { provider: 'auto' },
            categories: CATS,
            stageTypes: TYPES,
            minigames: [{ id: 'lockpick', label: 'Lockpick' }, { id: 'hack', label: 'Hack' }, { id: 'drill', label: 'Drill' }, { id: 'thermite', label: 'Thermite' }, { id: 'keypad', label: 'Keypad' }, { id: 'safe', label: 'Safe dial' }, { id: 'wires', label: 'Wires' }, { id: 'skillcheck', label: 'Skill check' }, { id: 'none', label: 'No minigame' }],
            anims: [{ id: 'lockpick', label: 'Lockpick (kneel)' }, { id: 'lockpick_stand', label: 'Lockpick (standing)' }, { id: 'hack', label: 'Hack (laptop on the floor)' }, { id: 'tablet', label: 'Hack (tablet in hand)' }, { id: 'keypad', label: 'Keypad' }, { id: 'work', label: 'Work on a panel' }, { id: 'drill', label: 'Drill' }, { id: 'thermite', label: 'Thermite' }, { id: 'plant', label: 'Plant a charge' }, { id: 'cut', label: 'Cut (kneel, tool)' }, { id: 'weld', label: 'Weld' }, { id: 'safe', label: 'Safe dial' }, { id: 'minisafe', label: 'Crouch at a small safe' }, { id: 'grab', label: 'Grab cash' }, { id: 'grab_low', label: 'Grab cash (low shelf)' }, { id: 'smash', label: 'Smash a display case' }, { id: 'search', label: 'Search' }, { id: 'pickup', label: 'Pick up from the floor' }, { id: 'carry', label: 'Carry (both arms)' }, { id: 'throw', label: 'Throw it away' }, { id: 'deliver', label: 'Hand over' }, { id: 'inspect', label: 'Inspect (clipboard)' }, { id: 'binoculars', label: 'Binoculars' }, { id: 'camera', label: 'Take a photo' }, { id: 'phone', label: 'Phone' }, { id: 'handsup', label: 'Hands up' }, { id: 'outfit', label: 'Change clothes' }, { id: 'grab_till', label: 'Snatch off the counter' }, { id: 'kneel', label: 'Kneel down (low search, pick up)' }],
            dispatchCodes: [{ id: '10-90', label: '10-90 Bank robbery' }, { id: '10-68', label: '10-68 Store robbery' }, { id: '10-64', label: '10-64 ATM robbery' }, { id: '10-31', label: '10-31 Burglary' }, { id: '10-80', label: '10-80 Armoured truck' }, { id: '10-99', label: '10-99 Jewellery robbery' }, { id: '10-91', label: '10-91 Suspicious activity' }, { id: '10-71', label: '10-71 Shots fired' }, { id: '10-13', label: '10-13 Officer needs help' }],
            accounts: ['cash', 'bank', 'black_money'],
            blipColors: [{ id: 0, label: 'White' }, { id: 1, label: 'Red' }, { id: 2, label: 'Green' }, { id: 3, label: 'Blue' }, { id: 5, label: 'Yellow' }, { id: 7, label: 'Violet' }, { id: 8, label: 'Pink' }, { id: 17, label: 'Orange' }, { id: 25, label: 'Dark green' }, { id: 26, label: 'Light blue' }, { id: 27, label: 'Purple' }, { id: 29, label: 'Dark blue' }, { id: 38, label: 'Apex blue' }, { id: 40, label: 'Grey' }, { id: 46, label: 'Gold' }, { id: 47, label: 'Orange (light)' }, { id: 49, label: 'Red (dark)' }, { id: 59, label: 'Crimson' }, { id: 69, label: 'Mint' }, { id: 84, label: 'Cyan' }],
            blipSprites: [{ id: 500, label: 'Bank' }, { id: 52, label: 'Store' }, { id: 108, label: 'ATM' }, { id: 617, label: 'Jewellery' }, { id: 40, label: 'House' }, { id: 67, label: 'Armoured truck' }, { id: 473, label: 'Warehouse' }, { id: 679, label: 'Casino' }, { id: 499, label: 'Lab' }, { id: 59, label: 'Pawn shop' }, { id: 455, label: 'Yacht' }, { id: 795, label: 'Train' }, { id: 161, label: 'Heist' }, { id: 156, label: 'Skull' }, { id: 496, label: 'Vault' }, { id: 434, label: 'Crate' }, { id: 478, label: 'Cash' }, { id: 351, label: 'Target' }, { id: 280, label: 'Star' }, { id: 306, label: 'Padlock' }, { id: 596, label: 'Detonator' }],
            guards: [{ model: 's_m_m_security_01', label: 'Security guard' }, { model: 'mp_m_securoguard_01', label: 'Securoserv guard' }, { model: 's_m_m_highsec_01', label: 'High security A' }, { model: 's_m_m_highsec_02', label: 'High security B' }, { model: 's_m_m_armoured_01', label: 'Armoured guard A' }, { model: 's_m_y_swat_01', label: 'SWAT' }, { model: 's_m_y_blackops_01', label: 'Black ops' }, { model: 's_m_m_bouncer_01', label: 'Bouncer' }],
            weapons: [{ id: 'WEAPON_UNARMED', label: 'Unarmed' }, { id: 'WEAPON_NIGHTSTICK', label: 'Nightstick' }, { id: 'WEAPON_STUNGUN', label: 'Stun gun' }, { id: 'WEAPON_PISTOL', label: 'Pistol' }, { id: 'WEAPON_COMBATPISTOL', label: 'Combat pistol' }, { id: 'WEAPON_MICROSMG', label: 'Micro SMG' }, { id: 'WEAPON_SMG', label: 'SMG' }, { id: 'WEAPON_PUMPSHOTGUN', label: 'Pump shotgun' }, { id: 'WEAPON_CARBINERIFLE', label: 'Carbine rifle' }, { id: 'WEAPON_ASSAULTRIFLE', label: 'Assault rifle' }],
            vehicles: [{ model: 'kuruma', label: 'Kuruma' }, { model: 'kuruma2', label: 'Kuruma (armoured)' }, { model: 'sultan', label: 'Sultan' }, { model: 'baller', label: 'Baller' }, { model: 'granger', label: 'Granger' }, { model: 'burrito3', label: 'Burrito van' }, { model: 'speedo', label: 'Speedo van' }, { model: 'stockade', label: 'Stockade (armoured truck)' }, { model: 'sanchez', label: 'Sanchez' }, { model: 'dinghy', label: 'Dinghy' }],
            lootProps: [{ model: 'hei_prop_heist_cash_pile', label: 'Cash pile (heist)', kind: 'cash' }, { model: 'prop_cash_pile_01', label: 'Cash pile A', kind: 'cash' }, { model: 'prop_money_bag_01', label: 'Money bag', kind: 'cash' }, { model: 'hei_prop_hei_cash_trolly_01', label: 'Cash trolley A', kind: 'cash' }, { model: 'hei_prop_hei_cash_trolly_02', label: 'Cash trolley B', kind: 'cash' }, { model: 'prop_gold_trolly_full', label: 'Gold trolley', kind: 'gold' }, { model: 'h4_prop_h4_gold_stack_01a', label: 'Gold stack', kind: 'gold' }, { model: 'prop_jewel_02b', label: 'Jewel tray A', kind: 'jewel' }, { model: 'prop_ld_case_01', label: 'Briefcase', kind: 'case' }, { model: 'prop_security_case_01', label: 'Security case', kind: 'case' }, { model: 'hei_prop_heist_bag', label: 'Duffel bag', kind: 'bag' }, { model: 'prop_cs_cardbox_01', label: 'Cardboard box', kind: 'box' }],
            npcs: [{ model: 'mp_m_shopkeep_01', label: 'Shopkeeper (24/7)' }, { model: 'a_m_m_business_01', label: 'Businessman' }, { model: 'a_m_y_business_02', label: 'Young suit' }, { model: 'ig_lester', label: 'Lester' }, { model: 'ig_lamardavis', label: 'Lamar' }, { model: 's_m_m_movprem_01', label: 'Mob boss' }],
            scenarios: [{ id: 'WORLD_HUMAN_SMOKING', label: 'Smoking' }, { id: 'WORLD_HUMAN_STAND_MOBILE', label: 'On the phone' }, { id: 'WORLD_HUMAN_LEANING', label: 'Leaning' }, { id: 'WORLD_HUMAN_CLIPBOARD', label: 'Clipboard' }, { id: 'WORLD_HUMAN_GUARD_STAND', label: 'Guard stand' }]
        };

        function stage(type, id, o) {
            var st = A.hc.newStage(type, id);
            Object.keys(o || {}).forEach(function (k) {
                if (o[k] && typeof o[k] === 'object' && !Array.isArray(o[k]) && st[k] && typeof st[k] === 'object') { Object.assign(st[k], o[k]); }
                else { st[k] = o[k]; }
            });
            return st;
        }

        var draft = null;
        var selected = 's_3';
        var dirty = true;
        var placing = { active: false, what: '', stageId: '', index: 0, rot: -1 };
        var camera = { free: false };

        function makeDraft() {
            A.state.config = config;
            return {
                id: 'h_1', name: 'Fleeca Bank Legion', category: 'bank', description: 'Hack the front security, drill the vault door, grab the trolleys and get out before the police close the block.',
                difficulty: 3, icon: '', enabled: true, live: false,
                blip: { enabled: true, sprite: 500, color: 38, scale: 0.8, label: '', show: 'always' },
                start: { mode: 'target', pos: P(149.5, -1042.4, 29.37), heading: 340, radius: 1.5, label: 'Rob the bank', item: '', npc: { model: 'a_m_m_business_01', scenario: 'WORLD_HUMAN_SMOKING' } },
                requirements: { police: 2, items: [{ name: 'laptop', count: 1, consume: false }, { name: 'drill', count: 1, consume: false }], crew: { min: 1, max: 4 }, blacklistJobs: ['police', 'ambulance'], schedule: { enabled: false, from: 22, to: 6 }, weekdays: [] },
                cooldown: { global: 3600, player: 7200 }, timeLimit: 900,
                police: { alertOnStart: false, code: '10-90', message: 'Fleeca bank robbery in progress', blipTime: 180, heat: 2 },
                alarm: { sound: true, seconds: 60, radius: 60 },
                escape: { enabled: true, mode: 'leave', radius: 160, seconds: 120, pos: P(0, 0, 0) },
                rewards: { cash: { min: 25000, max: 45000, account: 'black_money' }, items: [{ name: 'markedbills', min: 2, max: 6, chance: 0.8 }], split: 'even', bonus: { noAlarm: 0.15, fast: 0.1, fastSeconds: 300 } },
                stages: [
                    stage('hack', 's_1', { label: 'Hack the security panel', pos: P(147.0, -1045.7, 29.37), heading: 160, item: 'laptop', minigame: { id: 'hack', difficulty: 3 }, alarm: { chance: 0.25 }, alert: { enabled: true, code: '10-90', message: 'Silent alarm at the Fleeca bank' } }),
                    stage('door', 's_2', { label: 'Open the teller gate', pos: P(147.5, -1044.4, 29.37), door: { model: 'v_ilev_gb_teldr', pos: P(147.5, -1044.4, 29.37), action: 'unlock' } }),
                    stage('drill', 's_3', { label: 'Drill the vault door', pos: P(147.5, -1046.9, 29.37), heading: 250, item: 'drill', minigame: { id: 'drill', difficulty: 3 }, duration: 25, alarm: { chance: 0.6 }, loot: [{ name: 'money', min: 500, max: 1200, chance: 1 }] }),
                    stage('grab', 's_4', { label: 'Grab the cash trolley', pos: P(148.6, -1049.2, 29.37), heading: 70, duration: 12, prop: { model: 'hei_prop_hei_cash_trolly_01', pos: P(148.6, -1049.2, 29.37), heading: 70, remove: true }, loot: [{ name: 'money', min: 4000, max: 9000, chance: 1 }] }),
                    stage('escape', 's_5', { label: 'Get out of the area', target: { pos: P(0, 0, 0), radius: 5 } })
                ],
                meta: { author: 'Local', created: 0, updated: Math.floor(Date.now() / 1000) - 3600, plays: 12, lastPlayed: 0, version: 1 }
            };
        }

        function publish() {
            post('state', { blueprint: A.clone(draft), selectedStage: selected, dirty: dirty, placing: placing, camera: camera });
        }

        var heists = [
            { id: 'h_1', name: 'Fleeca Bank Legion', category: 'bank', difficulty: 3, live: true, enabled: true, stages: 5, plays: 12, updated: Math.floor(Date.now() / 1000) - 3600, author: 'Local' },
            { id: 'h_2', name: '24/7 Strawberry', category: 'store', difficulty: 1, live: true, enabled: true, stages: 4, plays: 87, updated: Math.floor(Date.now() / 1000) - 86400 * 2, author: 'Local' },
            { id: 'h_3', name: 'Vangelico', category: 'jewelry', difficulty: 3, live: false, enabled: true, stages: 7, plays: 3, updated: Math.floor(Date.now() / 1000) - 86400 * 9, author: 'Local' },
            { id: 'h_4', name: 'Humane Labs data theft', category: 'lab', difficulty: 4, live: false, enabled: false, stages: 6, plays: 0, updated: Math.floor(Date.now() / 1000) - 86400 * 30, author: 'Local' }
        ];
        var templates = [
            { id: 'fleeca_classic', name: 'Fleeca Bank (classic)', category: 'bank', difficulty: 3, description: 'Hack the front security, drill the vault door, grab the trolleys and get out before the police close the block.', stages: 7, hasCoords: true },
            { id: 'store_quick', name: '24/7 Store (quick rob)', category: 'store', difficulty: 1, description: 'A one minute register job: lockpick the till, grab the cash, run before the cops arrive.', stages: 4, hasCoords: true },
            { id: 'atm_thermite', name: 'ATM (thermite)', category: 'atm', difficulty: 2, description: 'Burn an ATM open with thermite and grab the cassette before the alarm brings a patrol.', stages: 3, hasCoords: true },
            { id: 'vangelico', name: 'Vangelico Jewellery', category: 'jewelry', difficulty: 3, description: 'Disable the cameras, smash the display cases one after another, and carry the bag to the getaway car.', stages: 7, hasCoords: true },
            { id: 'house_burglary', name: 'House burglary', category: 'house', difficulty: 1, description: 'Lockpick the door at night, search the rooms for valuables and crack the bedroom safe.', stages: 5, hasCoords: true },
            { id: 'armoured_truck', name: 'Armoured truck', category: 'truck', difficulty: 3, description: 'A parked Stockade with two guards. Deal with them, thermite the rear doors and carry the cases to your van.', stages: 5, hasCoords: true },
            { id: 'pacific_standard', name: 'Pacific Standard (big score)', category: 'vault', difficulty: 5, description: 'The full bank: hack the lobby, blow the upstairs gate, keypad the vault, grab the trolleys under camera cover, escape by the getaway car.', stages: 12, hasCoords: true },
            { id: 'casino_vault', name: 'Casino vault (silent)', category: 'casino', difficulty: 5, description: 'A silent approach: keycards, hacked cameras, a vault keypad and gold you have to carry out slowly.', stages: 5, hasCoords: true },
            { id: 'blank', name: 'Blank (start from nothing)', category: 'custom', difficulty: 2, description: 'An empty blueprint with sensible defaults. Place the start point, add stages.', stages: 0, hasCoords: false }
        ];

        A.devAnswer = function (name, data) {
            data = data || {};
            switch (name) {
                case 'hc:edit':
                    draft = A.clone(data.blueprint);
                    dirty = true;
                    setTimeout(publish, 0);
                    return { ok: true };
                case 'hc:select':
                    selected = data.stageId || '';
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:place':
                    placing = { active: true, what: data.what, stageId: data.stageId || '', index: Number(data.index) || 0, rot: -1 };
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:placeCancel':
                    placing = { active: false, rot: -1 };
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:placeRotate':
                    if (data.reset) { placing.rot = -1; }
                    else { placing.rot = (((placing.rot < 0 ? 0 : placing.rot) + (Number(data.delta) || 0)) % 360 + 360) % 360; }
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:camera':
                    camera = { free: !!data.free };
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:save':
                    dirty = false;
                    if (!draft.id) { draft.id = 'h_' + (heists.length + 1); heists.push({ id: draft.id, name: draft.name, category: draft.category, difficulty: draft.difficulty, live: false, enabled: true, stages: draft.stages.length, plays: 0, updated: Math.floor(Date.now() / 1000), author: 'Local' }); }
                    setTimeout(function () { post('saved', { id: draft.id, name: draft.name }); publish(); post('heistList', { list: heists }); }, 60);
                    return { ok: true };
                case 'hc:new':
                    draft = makeDraft();
                    draft.id = ''; draft.name = ''; draft.category = data.category || 'custom'; draft.stages = []; draft.live = false;
                    draft.start.pos = P(0, 0, 0);
                    selected = ''; dirty = true;
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:load':
                    draft = makeDraft();
                    heists.forEach(function (h) { if (h.id === data.id) { draft.id = h.id; draft.name = h.name; draft.category = h.category; draft.live = h.live; draft.enabled = h.enabled; draft.difficulty = h.difficulty; } });
                    selected = ''; dirty = false;
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:list':
                    setTimeout(function () { post('heistList', { list: heists }); }, 0);
                    return 1;
                case 'hc:templates':
                    setTimeout(function () { post('templates', { list: templates }); }, 0);
                    return 1;
                case 'hc:template':
                    draft = makeDraft();
                    draft.id = ''; dirty = true; selected = '';
                    templates.forEach(function (t) { if (t.id === data.id) { draft.name = t.name; draft.category = t.category; draft.difficulty = t.difficulty; } });
                    setTimeout(publish, 0);
                    return 1;
                case 'hc:setLive':
                    heists.forEach(function (h) { if (h.id === data.id) { h.live = !!data.live; } });
                    if (draft && draft.id === data.id) { draft.live = !!data.live; }
                    setTimeout(function () { post('heistList', { list: heists }); publish(); post('toast', { text: data.live ? 'Heist is now live.' : 'Heist taken offline.', kind: 'success' }); }, 0);
                    return 1;
                case 'hc:setEnabled':
                    heists.forEach(function (h) { if (h.id === data.id) { h.enabled = !!data.enabled; } });
                    if (draft && draft.id === data.id) { draft.enabled = !!data.enabled; }
                    setTimeout(function () { post('heistList', { list: heists }); publish(); }, 0);
                    return 1;
                case 'hc:delete':
                    heists = heists.filter(function (h) { return h.id !== data.id; });
                    setTimeout(function () { post('heistList', { list: heists }); }, 0);
                    return 1;
                case 'hc:duplicate':
                    heists.forEach(function (h) { if (h.id === data.id) { heists.push(Object.assign({}, h, { id: 'h_' + (heists.length + 9), name: h.name + ' copy', live: false, plays: 0 })); } });
                    setTimeout(function () { post('heistList', { list: heists }); }, 0);
                    return 1;
                case 'hc:export':
                    setTimeout(function () { post('exported', { id: data.id, name: 'Fleeca Bank Legion', json: JSON.stringify(draft, null, 2) }); }, 0);
                    return 1;
                case 'hc:admin':
                    setTimeout(function () {
                        post('adminData', {
                            active: [{ id: 'i_1', heistId: 'h_2', heistName: '24/7 Strawberry', crew: 2, stage: 2, stages: 4, elapsed: 95, test: false }],
                            cooldowns: { h_1: Math.floor(Date.now() / 1000) + 1500, h_2: Math.floor(Date.now() / 1000) - 10 },
                            heat: 3.5,
                            stats: { h_1: { plays: 12, completed: 8, failed: 4, paidCash: 214000 }, h_2: { plays: 87, completed: 71, failed: 16, paidCash: 96000 } }
                        });
                    }, 0);
                    return 1;
                case 'hc:aiScan':
                    setTimeout(function () { post('aiScan', { objects: 42, atms: 2, tills: 1, safes: 0, vaultDoors: 1, doors: 4, known: [{ id: 'fleeca_legion', name: 'Fleeca Bank, Legion Square', category: 'bank', dist: 12 }] }); }, 200);
                    return 1;
                case 'hc:ai':
                    setTimeout(function () {
                        var mode = data.mode;
                        var result;
                        if (mode === 'ask') {
                            result = { answer: 'A Keypad stage with an empty code gets a fresh random code every run. Put a Search stage before it: the search reveals the code and the HUD shows it as a chip.', actions: [{ type: 'section', value: 'stages', label: 'Go to stages' }, { type: 'stageType', value: 'search', label: 'Add a Search stage' }] };
                        } else if (mode === 'balance') {
                            result = { changes: [{ path: 'rewards.cash.max', from: 45000, to: 38000, why: 'Five stages at difficulty 3 pay around 30k on comparable servers.' }, { path: 'cooldown.global', from: 3600, to: 5400, why: 'A bank with a 12 min time limit needs longer between runs.' }], notes: 'The payout is a little high for the effort.', blueprint: A.clone(draft) };
                        } else {
                            var bp = makeDraft();
                            bp.id = ''; bp.name = 'Legion Square ATM run'; bp.category = 'atm'; bp.difficulty = 2;
                            bp.stages = [stage('thermite', 's_1', { label: 'Burn the ATM open', item: 'thermite' }), stage('grab', 's_2', { label: 'Take the cassette' }), stage('escape', 's_3', { label: 'Get clear' })];
                            result = { blueprint: bp, notes: 'Two ATMs and a bank door within 30 m. A quick thermite job fits the spot.', warnings: ['The escape zone was left at the player position.'] };
                        }
                        post('aiAnswer', { requestId: data.requestId, ok: true, mode: mode, result: result });
                    }, 1400);
                    return 1;
                case 'hc:locale':
                    setTimeout(function () { post('locale', { dict: {}, code: data.code || 'en', list: ['en', 'pt', 'es'], own: !!data.code, serverDefault: 'en' }); }, 0);
                    return 1;
                case 'hc:test':
                    setTimeout(function () { post('toast', { text: 'Test run started (dev).', kind: 'success' }); }, 0);
                    return { ok: true };
                case 'hc:close':
                    setTimeout(function () { post('close', {}); }, 0);
                    return 1;
                default:
                    return 1;
            }
        };

        /* screenshots: freeze every transition so a capture never lands mid-slide */
        if (QS.still === '1') { document.body.classList.add('still'); }

        draft = makeDraft();
        if (QS.empty === '1') { draft.stages = []; draft.name = ''; draft.id = ''; draft.start.pos = P(0, 0, 0); selected = ''; }

        post('open', {
            config: config,
            locale: { dict: {}, code: 'en', list: ['en', 'pt', 'es'], own: false, serverDefault: 'en' },
            heists: heists,
            items: ITEMS,
            version: '1.0.0',
            pos: P(215.4, -810.3, 30.7),
            mode: QS.mode === 'admin' ? 'admin' : 'creator',
            prefs: { tourDone: QS.tour === '1' ? false : true }
        });
        publish();
        post('heistList', { list: heists });
        post('templates', { list: templates });
        post('aiScan', { objects: 42, atms: 2, tills: 1, safes: 0, vaultDoors: 1, doors: 4, known: [{ id: 'fleeca_legion', name: 'Fleeca Bank, Legion Square', category: 'bank', dist: 12 }] });

        setTimeout(function () {
            if (QS.section && A.Shell) { A.Shell.setSection(QS.section); }
            if (QS.drawer && A.Library) { A.Library.open(QS.drawer); }
            if (QS.placing === '1') { A.devAnswer('hc:place', { what: 'stage', stageId: 's_3' }); }
            if (QS.freecam === '1') { A.devAnswer('hc:camera', { free: true }); }
            if (QS.modal === 'settings' || QS.modal === 'help') { A.Dialogs.open(QS.modal); }
            if (QS.modal === 'addstage' && A.Editor) { A.Editor.addStagePicker(); }
            if (QS.modal === 'new' && A.Library) { A.Library.newHeist(); }
            if (QS.palette === '1' && A.Shell) { A.Shell.openPalette(''); }
            if (QS.ai === 'result' && A.AI) { A.AI.request('auto', '', false); }
            if (QS.admin === '1') { A.send('hc:admin', { op: 'list' }); }
        }, 80);

        window.setInterval(function () {
            var s = A.state.screen;
            post('cursor', { x: 210 + s.x * 40, y: -830 + s.y * 40, z: 30.5 + s.y * 2, dist: 6 + s.x * 20, hit: true, model: 'prop_atm_01', sx: s.px, sy: s.py });
        }, 250);
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }

}(window, document));
