/*
 * Vice Beach Roleplay - loading screen logic (clean rewrite).
 * Data comes from config.js (LoadingScreenConfig) and updates.js (VBRP_UPDATES).
 * All data is written with textContent, never innerHTML.
 * The game shutdown itself is handled by the resource's client.lua
 * (loadscreen_manual_shutdown); this script only posts 'loadingComplete'
 * as a window message and never calls a NUI callback.
 */
(function () {
    'use strict';

    var CFG = window.LoadingScreenConfig || (typeof LoadingScreenConfig !== 'undefined' ? LoadingScreenConfig : {});
    var UPDATES = Array.isArray(window.VBRP_UPDATES) ? window.VBRP_UPDATES : [];
    var $ = function (id) { return document.getElementById(id); };
    var reduceMotion = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);

    function el(tag, className, text) {
        var node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    function get(path, fallback) {
        var v = CFG;
        var keys = path.split('.');
        for (var i = 0; i < keys.length; i++) {
            if (v && typeof v === 'object' && keys[i] in v) v = v[keys[i]]; else return fallback;
        }
        return v;
    }

    /* ------------------------------------------------------------------
     * Static text
     * ---------------------------------------------------------------- */
    function initText() {
        var name = get('server.name', 'Vice Beach Roleplay');
        document.title = name;
        if ($('server-name')) $('server-name').textContent = name;
        if ($('server-tagline')) $('server-tagline').textContent = get('server.tagline', '');
        if ($('welcome-description')) $('welcome-description').textContent = get('server.description', '');
    }

    /* ------------------------------------------------------------------
     * Background video with image fallback
     * ---------------------------------------------------------------- */
    function initBackground() {
        var video = $('background-video');
        var fallback = $('bg-fallback');
        var fbSrc = get('effects.backgroundVideo.fallbackImage', '');
        if (fallback && fbSrc) fallback.setAttribute('src', fbSrc);
        if (!video) return;
        if (!get('effects.backgroundVideo.enabled', true)) {
            video.style.display = 'none';
            return;
        }
        video.addEventListener('playing', function () { video.classList.add('is-playing'); });
        video.addEventListener('error', function () { video.style.display = 'none'; }, true);
        try {
            var p = video.play();
            if (p && p.catch) p.catch(function () { video.style.display = 'none'; });
        } catch (e) { video.style.display = 'none'; }
    }

    /* ------------------------------------------------------------------
     * Discord button: native open, window.open, then clipboard fallback
     * ---------------------------------------------------------------- */
    function copyToClipboard(text) {
        try {
            if (navigator.clipboard && navigator.clipboard.writeText) {
                navigator.clipboard.writeText(text);
                return true;
            }
        } catch (e) { /* fall through */ }
        try {
            var ta = document.createElement('textarea');
            ta.value = text;
            ta.style.position = 'fixed';
            ta.style.opacity = '0';
            document.body.appendChild(ta);
            ta.select();
            var ok = document.execCommand && document.execCommand('copy');
            document.body.removeChild(ta);
            return !!ok;
        } catch (e2) { return false; }
    }

    function initDiscord() {
        var btn = $('discord-btn');
        var cfg = get('socialMedia.discord', null);
        if (!btn || !cfg || !cfg.enabled || !cfg.url) return;
        btn.hidden = false;
        btn.setAttribute('href', cfg.url);
        var label = $('discord-label');
        btn.addEventListener('click', function (ev) {
            ev.preventDefault();
            var opened = false;
            try {
                if (typeof window.invokeNative === 'function') {
                    window.invokeNative('openUrl', cfg.url);
                    opened = true;
                }
            } catch (e) { opened = false; }
            if (!opened) {
                try { opened = !!window.open(cfg.url, '_blank'); } catch (e2) { opened = false; }
            }
            if (!opened && copyToClipboard(cfg.url) && label) {
                label.textContent = 'Link copied';
                setTimeout(function () { label.textContent = 'Discord'; }, 2500);
            }
        });
    }

    /* ------------------------------------------------------------------
     * City updates feed (3 newest, accordion with auto-rotate)
     * ---------------------------------------------------------------- */
    var GROUPS = [['added', 'Added'], ['changed', 'Changed'], ['fixed', 'Fixed'], ['removed', 'Removed']];

    function buildRelease(u) {
        var card = el('article', 'release');
        var head = el('div', 'release-head');
        head.appendChild(el('span', 'badge', u.version || ''));
        head.appendChild(el('span', 'release-title', u.title || ''));
        head.appendChild(el('span', 'release-date', u.date || ''));
        card.appendChild(head);

        var body = el('div', 'release-body');
        var inner = el('div', 'release-inner');
        var scroll = el('div', 'release-scroll');
        GROUPS.forEach(function (g) {
            var items = Array.isArray(u[g[0]]) ? u[g[0]] : [];
            if (!items.length) return;
            var group = el('div', 'group ' + g[0]);
            group.appendChild(el('div', 'group-label', g[1]));
            var ul = el('ul');
            items.forEach(function (t) { ul.appendChild(el('li', '', t)); });
            group.appendChild(ul);
            scroll.appendChild(group);
        });
        inner.appendChild(scroll);
        body.appendChild(inner);
        card.appendChild(body);
        return card;
    }

    function initUpdates() {
        var list = $('updates-list');
        if (!list) return;
        var max = get('updates.maxShown', 3);
        var shown = UPDATES.slice(0, max);
        var cards = shown.map(buildRelease);
        cards.forEach(function (c) { list.appendChild(c); });
        if ($('updates-count')) {
            $('updates-count').textContent = shown.length ? 'Latest ' + shown[0].version : '';
        }
        if (!cards.length) return;

        var current = 0;
        var paused = false;
        var timer = null;
        function open(i) {
            current = i;
            cards.forEach(function (c, idx) { c.classList.toggle('open', idx === i); });
        }
        function schedule() {
            if (timer) clearInterval(timer);
            if (cards.length < 2 || reduceMotion) return;
            timer = setInterval(function () {
                if (!paused) open((current + 1) % cards.length);
            }, Math.max(3, get('updates.rotateSeconds', 9)) * 1000);
        }
        cards.forEach(function (c, idx) {
            c.addEventListener('click', function () { open(idx); schedule(); });
            c.addEventListener('mouseenter', function () { paused = true; });
            c.addEventListener('mouseleave', function () { paused = false; });
        });
        open(0);
        schedule();
    }

    /* ------------------------------------------------------------------
     * Ownership panel (data: config.js -> ownership)
     * ---------------------------------------------------------------- */
    var AVATAR_EXT = ['png', 'jpg', 'jpeg', 'webp'];

    /* Round picture: assets/staff/<name in lowercase>.png (then .jpg, .jpeg, .webp). No file = initials. */
    function ownAvatar(m) {
        var wrap = el('div', 'own-avatar');
        var initials = String(m.name || '?').replace(/[^A-Za-z0-9 ]/g, '').trim();
        wrap.appendChild(el('span', 'own-initials', (initials.slice(0, 2) || '?').toUpperCase()));

        var folder = get('ownership.avatarFolder', 'assets/staff/');
        var slug = String(m.name || '').toLowerCase().replace(/[^a-z0-9]/g, '');
        var candidates = m.avatar ? [m.avatar] : AVATAR_EXT.map(function (e) { return folder + slug + '.' + e; });
        var i = 0;
        var img = new Image();
        img.className = 'own-img';
        img.alt = '';
        img.decoding = 'async';
        img.onload = function () { wrap.appendChild(img); wrap.classList.add('has-img'); };
        img.onerror = function () {
            i += 1;
            if (i < candidates.length) img.src = candidates[i];
        };
        if (slug || m.avatar) img.src = candidates[0];
        return wrap;
    }

    function ownCard(m, big) {
        var card = el('div', 'own-card' + (big ? ' own-big' : ''));
        if (big && m.badge) card.appendChild(el('span', 'badge own-badge', m.badge));
        card.appendChild(ownAvatar(m));
        var text = el('div', 'own-text');
        text.appendChild(el('div', 'own-name', m.name));
        text.appendChild(el('div', 'own-role', m.title));
        if (m.reportsTo) text.appendChild(el('div', 'own-reports', 'Reports to ' + m.reportsTo));
        if (m.focus) text.appendChild(el('div', 'own-focus', m.focus));
        card.appendChild(text);
        return card;
    }

    function initOwnership() {
        var cfg = get('ownership', null);
        var panel = $('ownership');
        if (!panel || !cfg || !Array.isArray(cfg.members) || !cfg.members.length) return;
        if ($('own-title')) $('own-title').textContent = cfg.title || 'Ownership';
        if ($('own-note')) $('own-note').textContent = cfg.note || '';
        if ($('own-foot')) {
            $('own-foot').textContent = cfg.footer || '';
            $('own-foot').hidden = !cfg.footer;
        }
        var owners = $('own-owners'), grid = $('own-grid');
        cfg.members.forEach(function (m) {
            if (!m || !m.name) return;
            if (m.owner) owners.appendChild(ownCard(m, true)); else grid.appendChild(ownCard(m, false));
        });
        owners.hidden = !owners.children.length;
        grid.hidden = !grid.children.length;
        panel.hidden = false;
        var welcome = panel.parentNode;
        if (welcome && welcome.classList) welcome.classList.add('has-own');   // the logo block shrinks to make room
    }

    /* ------------------------------------------------------------------
     * Tip of the day
     * ---------------------------------------------------------------- */
    function initTips() {
        var node = $('tip-text');
        var tips = get('tips', []);
        if (!node || !tips.length) return;
        var i = Math.floor(Math.random() * tips.length);
        node.textContent = tips[i];
        if (tips.length < 2) return;
        setInterval(function () {
            node.classList.add('fade');
            setTimeout(function () {
                i = (i + 1) % tips.length;
                node.textContent = tips[i];
                node.classList.remove('fade');
            }, reduceMotion ? 0 : 500);
        }, 8000);
    }

    /* ------------------------------------------------------------------
     * Progress + status
     * ---------------------------------------------------------------- */
    var progress = 0;
    var completed = false;
    var realEventsSeen = false;
    var statusLockedUntil = 0;
    var msgIndex = 0;

    function setStatus(text, holdMs) {
        var node = $('loading-status');
        if (!node || !text) return;
        node.textContent = String(text).slice(0, 120);
        statusLockedUntil = Date.now() + (holdMs || 0);
    }

    function setProgress(pct) {
        pct = Math.max(0, Math.min(100, Math.round(pct)));
        if (pct < progress) return;
        progress = pct;
        var fill = $('loading-progress-fill');
        if (fill) fill.style.width = pct + '%';
        if ($('loading-percentage')) $('loading-percentage').textContent = pct + '%';
        var bar = $('progress-bar');
        if (bar) bar.setAttribute('aria-valuenow', String(pct));
        if (pct >= 100) complete();
    }

    function complete() {
        if (completed) return;
        completed = true;
        setStatus(get('loadingMessages', ['Welcome!']).slice(-1)[0], 0);
        window.postMessage({ eventName: 'loadingComplete' }, '*');
    }

    function rotateMessages() {
        var msgs = get('loadingMessages', []);
        if (!msgs.length) return;
        setStatus(msgs[0], 0);
        setInterval(function () {
            if (completed || Date.now() < statusLockedUntil) return;
            msgIndex = (msgIndex + 1) % (msgs.length - 1 || 1);
            setStatus(msgs[msgIndex], 0);
        }, 2600);
    }

    function startSimulation() {
        if (!get('loading.simulateProgress', false)) return;
        var duration = get('loading.duration', 30000);
        var steps = get('loading.steps', []);
        var start = Date.now();
        var timer = setInterval(function () {
            if (realEventsSeen || completed) { clearInterval(timer); return; }
            var pct = Math.min(100, ((Date.now() - start) / duration) * 100);
            for (var i = steps.length - 1; i >= 0; i--) {
                if (pct >= steps[i].progress - 5 && pct < 100 && Date.now() >= statusLockedUntil) {
                    setStatus(steps[i].message, 0);
                    break;
                }
            }
            setProgress(pct);
            if (pct >= 100) clearInterval(timer);
        }, 250);
    }

    function onGameMessage(ev) {
        var data = ev && ev.data;
        if (!data || typeof data !== 'object' || !data.eventName) return;
        switch (data.eventName) {
            case 'loadProgress':
                realEventsSeen = true;
                if (typeof data.loadFraction === 'number') setProgress(data.loadFraction * 100);
                break;
            case 'onLogLine':
                if (data.message) setStatus(String(data.message).replace(/^\s+|\s+$/g, ''), 2000);
                break;
            case 'onDataFileEntry':
            case 'startInitFunction':
            case 'startInitFunctionOrder':
            case 'startDataFileEntries':
            case 'performMapLoadFunction':
                var label = data.name || data.type;
                if (label) setStatus('Loading ' + label + '...', 1200);
                break;
            default:
                break;
        }
    }

    /* ------------------------------------------------------------------
     * Music player
     * ---------------------------------------------------------------- */
    function initMusic() {
        var player = $('music-player');
        var tracks = get('music.tracks', []);
        if (!player) return;
        if (!get('music.enabled', true) || !tracks.length) { player.hidden = true; return; }

        var audio = new Audio();
        audio.preload = 'auto';
        audio.volume = Math.max(0, Math.min(1, get('music.volume', 0.1)));
        var index = 0;
        var userPaused = false;

        function show() {
            var t = tracks[index];
            $('music-title').textContent = t.title || 'Track';
            $('music-artist').textContent = t.artist || '';
        }
        function syncUi() {
            player.classList.toggle('paused', audio.paused);
            player.classList.toggle('muted', audio.muted);
        }
        function tryPlay() {
            try {
                var p = audio.play();
                if (p && p.catch) p.catch(function () { syncUi(); });
            } catch (e) { /* autoplay blocked */ }
        }
        function load(i, autoplay) {
            index = (i + tracks.length) % tracks.length;
            audio.src = tracks[index].url;
            show();
            if (autoplay) tryPlay();
            syncUi();
        }

        audio.addEventListener('play', syncUi);
        audio.addEventListener('pause', syncUi);
        audio.addEventListener('ended', function () { load(index + 1, true); });
        audio.addEventListener('error', function () {
            if (tracks.length > 1) load(index + 1, !userPaused);
        });

        function toggle() {
            if (audio.paused) { userPaused = false; tryPlay(); } else { userPaused = true; audio.pause(); }
        }
        $('music-play-pause').addEventListener('click', toggle);
        $('music-prev').addEventListener('click', function () { load(index - 1, !userPaused); });
        $('music-next').addEventListener('click', function () { load(index + 1, !userPaused); });
        $('volume-btn').addEventListener('click', function () { audio.muted = !audio.muted; syncUi(); });

        if (get('advanced.enableKeyboardShortcuts', true)) {
            document.addEventListener('keydown', function (e) {
                if (e.code === 'Space' || e.key === ' ') { e.preventDefault(); toggle(); }
            });
        }

        // Autoplay can be blocked until the first interaction; retry once then.
        function firstGesture() {
            document.removeEventListener('pointerdown', firstGesture);
            document.removeEventListener('keydown', firstGesture);
            if (audio.paused && !userPaused && get('music.autoplay', true)) tryPlay();
        }
        document.addEventListener('pointerdown', firstGesture);
        document.addEventListener('keydown', firstGesture);

        load(0, get('music.autoplay', true));
    }

    /* ------------------------------------------------------------------
     * Very light particle layer
     * ---------------------------------------------------------------- */
    function initParticles() {
        var canvas = $('particles');
        if (!canvas || reduceMotion || !get('effects.particles.enabled', true)) return;
        var ctx = canvas.getContext && canvas.getContext('2d');
        if (!ctx) return;
        var count = get('effects.particles.count', 28);
        var w = 0, h = 0, dots = [];
        function resize() {
            w = canvas.width = window.innerWidth;
            h = canvas.height = window.innerHeight;
        }
        resize();
        window.addEventListener('resize', resize);
        for (var i = 0; i < count; i++) {
            dots.push({
                x: Math.random() * w, y: Math.random() * h,
                r: Math.random() * 1.6 + 0.4,
                v: Math.random() * 0.25 + 0.05,
                c: Math.random() < 0.5 ? '255,61,154' : '47,216,238'
            });
        }
        function frame() {
            ctx.clearRect(0, 0, w, h);
            dots.forEach(function (d) {
                d.y -= d.v;
                if (d.y < -4) { d.y = h + 4; d.x = Math.random() * w; }
                ctx.beginPath();
                ctx.fillStyle = 'rgba(' + d.c + ',0.55)';
                ctx.arc(d.x, d.y, d.r, 0, Math.PI * 2);
                ctx.fill();
            });
            requestAnimationFrame(frame);
        }
        frame();
    }

    /* ------------------------------------------------------------------
     * Boot
     * ---------------------------------------------------------------- */
    function boot() {
        window.addEventListener('message', onGameMessage);
        initText();
        initBackground();
        initDiscord();
        initUpdates();
        initOwnership();
        initTips();
        rotateMessages();
        startSimulation();
        initMusic();
        initParticles();
    }

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
    else boot();
})();
