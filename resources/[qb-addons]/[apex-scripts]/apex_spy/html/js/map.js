/* APEX SPY, tactical map.
   One 2048x3072 raster of the whole state (2 x 3 minimap tiles, restyled)
   drawn on a canvas with pan / zoom, and everything the network knows laid
   over it: devices, trails, perimeters, stations, the operator.

   World -> image:  ix = (x - L) / (R - L) * W     iy = (T - y) / (T - B) * H
   with the atlas bounds L -4137.4  T 8397.6  R 4860.5  B -5099.4. */
window.SpyMap = (function () {
    'use strict';

    var BOUNDS = { L: -4137.4, T: 8397.6, R: 4860.5, B: -5099.4 };
    var IW = 2048, IH = 3072;

    function SpyMap(canvas, opts) {
        this.c = canvas;
        this.ctx = canvas.getContext('2d');
        this.opts = opts || {};
        this.img = new Image();
        this.ready = false;
        this.scale = 0.35; this.ox = 0; this.oy = 0;
        this.devices = []; this.me = null; this.stations = [];
        this.selected = null; this.hover = null;
        this.layers = { trails: true, perims: true, stations: true, coverage: true };
        this.coverage = [];      // [{ x, y, range, kind }] signal sources
        this.mode = null;
        this.sweep = 0;
        this.drag = null; this.moved = false;
        this.dpr = window.devicePixelRatio || 1;
        this.running = false;
        this.units = 'kmh';
        var self = this;
        this.img.onload = function () { self.ready = true; self.fitAll(); };
        this.img.src = this.opts.src || 'img/map.jpg';
        this.bind();
    }

    var P = SpyMap.prototype;

    P.worldToImg = function (x, y) {
        return [(x - BOUNDS.L) / (BOUNDS.R - BOUNDS.L) * IW, (BOUNDS.T - y) / (BOUNDS.T - BOUNDS.B) * IH];
    };
    P.imgToWorld = function (ix, iy) {
        return [BOUNDS.L + ix / IW * (BOUNDS.R - BOUNDS.L), BOUNDS.T - iy / IH * (BOUNDS.T - BOUNDS.B)];
    };
    P.toScreen = function (x, y) {
        var p = this.worldToImg(x, y);
        return [this.ox + p[0] * this.scale, this.oy + p[1] * this.scale];
    };
    P.toWorld = function (sx, sy) {
        return this.imgToWorld((sx - this.ox) / this.scale, (sy - this.oy) / this.scale);
    };
    P.metresPerPixel = function () {
        return (BOUNDS.R - BOUNDS.L) / IW / this.scale;
    };

    P.resize = function () {
        var r = this.c.getBoundingClientRect();
        this.w = Math.max(1, r.width); this.h = Math.max(1, r.height);
        this.c.width = Math.round(this.w * this.dpr); this.c.height = Math.round(this.h * this.dpr);
    };

    P.start = function () {
        if (this.running) return;
        this.running = true;
        this.resize();
        var self = this;
        var loop = function () {
            if (!self.running) return;
            self.draw();
            requestAnimationFrame(loop);
        };
        requestAnimationFrame(loop);
    };
    P.stop = function () { this.running = false; };

    P.setData = function (devices, me, units) {
        this.devices = devices || [];
        this.me = me || this.me;
        if (units) this.units = units;
    };

    P.clampView = function () {
        var minScale = Math.min(this.w / IW, this.h / IH) * 0.9;
        this.scale = Math.max(minScale, Math.min(3.2, this.scale));
        var iw = IW * this.scale, ih = IH * this.scale;
        var padX = this.w * 0.5, padY = this.h * 0.5;
        this.ox = Math.min(padX, Math.max(this.w - iw - padX, this.ox));
        this.oy = Math.min(padY, Math.max(this.h - ih - padY, this.oy));
    };

    P.center = function (x, y, scale) {
        if (!this.w) this.resize();
        if (scale) this.scale = scale;
        var p = this.worldToImg(x, y);
        this.ox = this.w / 2 - p[0] * this.scale;
        this.oy = this.h / 2 - p[1] * this.scale;
        this.clampView();
    };

    P.fitPoints = function (pts) {
        if (!this.w) this.resize();
        if (!pts.length) { this.fitAll(); return; }
        var minx = 1e9, miny = 1e9, maxx = -1e9, maxy = -1e9;
        pts.forEach(function (p) { minx = Math.min(minx, p[0]); maxx = Math.max(maxx, p[0]); miny = Math.min(miny, p[1]); maxy = Math.max(maxy, p[1]); });
        var a = this.worldToImg(minx, maxy), b = this.worldToImg(maxx, miny);
        var iw = Math.max(80, b[0] - a[0]), ih = Math.max(80, b[1] - a[1]);
        this.scale = Math.min(this.w / (iw * 1.5), this.h / (ih * 1.5), 1.6);
        this.ox = this.w / 2 - (a[0] + iw / 2) * this.scale;
        this.oy = this.h / 2 - (a[1] + ih / 2) * this.scale;
        this.clampView();
    };
    P.fitAll = function () {
        var pts = this.devices.map(function (d) { return [d.x, d.y]; });
        if (this.me) pts.push([this.me.x, this.me.y]);
        if (pts.length) this.fitPoints(pts);
        else { this.scale = Math.min(this.w / IW, this.h / IH); this.ox = (this.w - IW * this.scale) / 2; this.oy = (this.h - IH * this.scale) / 2; }
    };
    P.zoomBy = function (f, sx, sy) {
        if (sx === undefined) { sx = this.w / 2; sy = this.h / 2; }
        var before = this.toWorld(sx, sy);
        this.scale *= f;
        this.clampView();
        var p = this.worldToImg(before[0], before[1]);
        this.ox = sx - p[0] * this.scale; this.oy = sy - p[1] * this.scale;
        this.clampView();
    };

    // ─── interaction ───
    P.bind = function () {
        var self = this, c = this.c;
        c.addEventListener('mousedown', function (e) {
            self.drag = { x: e.clientX, y: e.clientY, ox: self.ox, oy: self.oy }; self.moved = false;
            c.classList.add('dragging');
        });
        window.addEventListener('mousemove', function (e) {
            var r = c.getBoundingClientRect();
            self.mouse = [e.clientX - r.left, e.clientY - r.top];
            if (self.drag) {
                var dx = e.clientX - self.drag.x, dy = e.clientY - self.drag.y;
                if (Math.abs(dx) + Math.abs(dy) > 3) self.moved = true;
                self.ox = self.drag.ox + dx; self.oy = self.drag.oy + dy;
                self.clampView();
            } else {
                self.hover = self.hit(self.mouse[0], self.mouse[1]);
            }
        });
        window.addEventListener('mouseup', function (e) {
            if (!self.drag) return;
            c.classList.remove('dragging');
            var wasDrag = self.moved;
            self.drag = null;
            if (wasDrag) return;
            var r = c.getBoundingClientRect();
            var sx = e.clientX - r.left, sy = e.clientY - r.top;
            if (sx < 0 || sy < 0 || sx > r.width || sy > r.height) return;
            if (self.mode === 'perimeter') {
                var w = self.toWorld(sx, sy);
                if (self.opts.onPerimeter) self.opts.onPerimeter(w[0], w[1]);
                return;
            }
            var id = self.hit(sx, sy);
            if (self.opts.onSelect) self.opts.onSelect(id);
        });
        c.addEventListener('wheel', function (e) {
            e.preventDefault();
            var r = c.getBoundingClientRect();
            self.zoomBy(e.deltaY < 0 ? 1.18 : 1 / 1.18, e.clientX - r.left, e.clientY - r.top);
        }, { passive: false });
        c.addEventListener('dblclick', function (e) {
            var r = c.getBoundingClientRect();
            self.zoomBy(1.6, e.clientX - r.left, e.clientY - r.top);
        });
    };

    P.hit = function (sx, sy) {
        var best = null, bd = 16;
        for (var i = this.devices.length - 1; i >= 0; i--) {
            var d = this.devices[i];
            var p = this.toScreen(d.x, d.y);
            var dist = Math.hypot(p[0] - sx, p[1] - sy);
            if (dist < bd) { bd = dist; best = d.id; }
        }
        return best;
    };

    // ─── drawing ───
    function color(name) { return SpyTheme.css(name); }

    P.draw = function () {
        var ctx = this.ctx, dpr = this.dpr;
        if (this.c.clientWidth !== Math.round(this.w) || this.c.clientHeight !== Math.round(this.h)) { this.resize(); this.clampView(); }
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, this.w, this.h);
        ctx.fillStyle = '#07090C';
        ctx.fillRect(0, 0, this.w, this.h);
        if (!this.ready) return;

        ctx.imageSmoothingEnabled = true;
        ctx.drawImage(this.img, this.ox, this.oy, IW * this.scale, IH * this.scale);

        // vignette so the map fades into the frame
        var g = ctx.createRadialGradient(this.w / 2, this.h / 2, Math.min(this.w, this.h) * 0.35, this.w / 2, this.h / 2, Math.max(this.w, this.h) * 0.75);
        g.addColorStop(0, 'rgba(7,9,12,0)'); g.addColorStop(1, 'rgba(7,9,12,.75)');
        ctx.fillStyle = g; ctx.fillRect(0, 0, this.w, this.h);

        var brand = color('--brand-500'), data = color('--data'), online = color('--online'), alert = color('--alert'), threat = color('--threat');
        var self = this;

        // coverage: a translucent circle for every signal source (station
        // antenna + each repeater). Their union is where devices have signal.
        if (this.layers.coverage && this.coverage.length) {
            ctx.save();
            this.coverage.forEach(function (s) {
                var p = self.toScreen(s.x, s.y);
                var r = s.range / self.metresPerPixel();
                var col = s.kind === 'repeater' ? data : online;
                var g = ctx.createRadialGradient(p[0], p[1], r * 0.5, p[0], p[1], r);
                g.addColorStop(0, SpyTheme.rgba(col, .06));
                g.addColorStop(1, SpyTheme.rgba(col, .14));
                ctx.beginPath(); ctx.arc(p[0], p[1], r, 0, Math.PI * 2);
                ctx.fillStyle = g; ctx.fill();
                ctx.setLineDash([4, 5]); ctx.lineWidth = 1; ctx.strokeStyle = SpyTheme.rgba(col, .5); ctx.stroke(); ctx.setLineDash([]);
            });
            ctx.restore();
        }

        // perimeters
        if (this.layers.perims) this.devices.forEach(function (d) {
            if (d.type !== 'tracker' || !d.perimeter || !d.perimeter.r) return;
            var p = self.toScreen(d.perimeter.x, d.perimeter.y);
            var r = d.perimeter.r / self.metresPerPixel();
            ctx.beginPath(); ctx.arc(p[0], p[1], r, 0, Math.PI * 2);
            ctx.fillStyle = SpyTheme.rgba(brand, .07); ctx.fill();
            ctx.setLineDash([6, 5]); ctx.lineWidth = 1.2; ctx.strokeStyle = SpyTheme.rgba(brand, .7); ctx.stroke(); ctx.setLineDash([]);
        });

        // trails
        if (this.layers.trails) this.devices.forEach(function (d) {
            if (d.type !== 'tracker' || !d.trail || d.trail.length < 2) return;
            var sel = d.id === self.selected;
            ctx.lineWidth = sel ? 2.2 : 1.4; ctx.lineJoin = 'round'; ctx.lineCap = 'round';
            var n = d.trail.length;
            for (var i = 1; i < n; i++) {
                var a = self.toScreen(d.trail[i - 1].x, d.trail[i - 1].y), b = self.toScreen(d.trail[i].x, d.trail[i].y);
                ctx.strokeStyle = SpyTheme.rgba(data, 0.15 + 0.75 * (i / n));
                ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1]); ctx.stroke();
            }
        });

        // stations
        if (this.layers.stations) this.devices.forEach(function (d) {
            if (d.type !== 'station') return;
            var p = self.toScreen(d.x, d.y);
            ctx.save(); ctx.translate(p[0], p[1]); ctx.rotate(Math.PI / 4);
            ctx.fillStyle = '#0B0E13'; ctx.strokeStyle = brand; ctx.lineWidth = 1.6;
            ctx.beginPath(); ctx.rect(-6, -6, 12, 12); ctx.fill(); ctx.stroke();
            ctx.restore();
            ctx.fillStyle = brand; ctx.beginPath(); ctx.arc(p[0], p[1], 2, 0, Math.PI * 2); ctx.fill();
            // antenna range hint when selected
            if (d.id === self.selected) {
                ctx.beginPath(); ctx.arc(p[0], p[1], 2500 / self.metresPerPixel(), 0, Math.PI * 2);
                ctx.strokeStyle = SpyTheme.rgba(brand, .25); ctx.setLineDash([3, 6]); ctx.stroke(); ctx.setLineDash([]);
            }
            self.label(p, d.label, brand, d.id === self.selected || d.id === self.hover);
        });

        // devices
        var t = performance.now() / 1000;
        this.devices.forEach(function (d) {
            if (d.type === 'station') return;
            var p = self.toScreen(d.x, d.y);
            var sel = d.id === self.selected, hov = d.id === self.hover;
            var col = d.online === false ? alert : (d.signal === false ? color('--warn') : (d.type === 'tracker' ? data : (d.type === 'repeater' ? online : brand)));
            if (d.mode === 'stealth') col = threat;
            // selection halo
            if (sel) {
                var pr = 10 + 6 * (0.5 + 0.5 * Math.sin(t * 3));
                ctx.beginPath(); ctx.arc(p[0], p[1], pr, 0, Math.PI * 2); ctx.strokeStyle = SpyTheme.rgba(col, .6); ctx.lineWidth = 1.5; ctx.stroke();
            }
            // mic range ring
            if ((d.type === 'mic' || d.type === 'wire') && (sel || hov)) {
                var rr = (d.type === 'mic' ? 9 : 6) / self.metresPerPixel();
                ctx.beginPath(); ctx.arc(p[0], p[1], Math.max(rr, 8), 0, Math.PI * 2); ctx.fillStyle = SpyTheme.rgba(col, .12); ctx.fill();
            }
            ctx.save(); ctx.translate(p[0], p[1]);
            ctx.shadowColor = col; ctx.shadowBlur = 10;
            ctx.fillStyle = col; ctx.strokeStyle = '#07090C'; ctx.lineWidth = 1.5;
            if (d.type === 'tracker') {
                ctx.rotate(-(d.heading || 0) * Math.PI / 180);
                ctx.beginPath(); ctx.moveTo(0, -8); ctx.lineTo(6, 6); ctx.lineTo(0, 3); ctx.lineTo(-6, 6); ctx.closePath(); ctx.fill(); ctx.stroke();
            } else if (d.type === 'mic') {
                ctx.beginPath(); ctx.arc(0, 0, 5, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
                if (d.listeners > 0) { var w = 7 + 4 * ((t * 1.2) % 1); ctx.beginPath(); ctx.arc(0, 0, w, 0, Math.PI * 2); ctx.strokeStyle = SpyTheme.rgba(col, 1 - ((t * 1.2) % 1)); ctx.lineWidth = 1.2; ctx.stroke(); }
            } else if (d.type === 'wire') {
                ctx.beginPath(); ctx.arc(0, -2.5, 3, 0, Math.PI * 2); ctx.fill();
                ctx.beginPath(); ctx.moveTo(-5, 7); ctx.lineTo(5, 7); ctx.lineTo(0, 1); ctx.closePath(); ctx.fill();
            } else {
                ctx.beginPath(); ctx.rect(-5, -5, 10, 10); ctx.fill(); ctx.stroke();
            }
            ctx.restore();
            if (d.type === 'tracker' && d.moving) {
                ctx.beginPath(); ctx.arc(p[0], p[1], 12, 0, Math.PI * 2); ctx.strokeStyle = SpyTheme.rgba(col, .35); ctx.lineWidth = 1; ctx.stroke();
            }
            var show = sel || hov || self.scale > 0.9;
            if (show) {
                var txt = d.label + (d.type === 'tracker' && d.speed !== undefined ? '  ' + self.speedText(d.speed) : '');
                self.label(p, txt, col, sel || hov);
            }
        });

        // the operator
        if (this.me) {
            var m = this.toScreen(this.me.x, this.me.y);
            var ring = 8 + 10 * ((t * 0.8) % 1);
            ctx.beginPath(); ctx.arc(m[0], m[1], ring, 0, Math.PI * 2); ctx.strokeStyle = 'rgba(255,255,255,' + (0.6 * (1 - ((t * 0.8) % 1))) + ')'; ctx.lineWidth = 1.2; ctx.stroke();
            ctx.beginPath(); ctx.arc(m[0], m[1], 4.5, 0, Math.PI * 2); ctx.fillStyle = '#fff'; ctx.fill(); ctx.strokeStyle = '#07090C'; ctx.lineWidth = 2; ctx.stroke();
        }

        // radar sweep around the operator (or the centre of the view)
        var sc = this.me ? this.toScreen(this.me.x, this.me.y) : [this.w / 2, this.h / 2];
        this.sweep = (this.sweep + 0.012) % (Math.PI * 2);
        var R = Math.max(this.w, this.h);
        var sg = ctx.createConicGradient ? ctx.createConicGradient(this.sweep, sc[0], sc[1]) : null;
        if (sg) {
            sg.addColorStop(0, SpyTheme.rgba(brand, .0)); sg.addColorStop(0.08, SpyTheme.rgba(brand, .10)); sg.addColorStop(0.1, SpyTheme.rgba(brand, 0)); sg.addColorStop(1, SpyTheme.rgba(brand, 0));
            ctx.fillStyle = sg; ctx.beginPath(); ctx.arc(sc[0], sc[1], R, 0, Math.PI * 2); ctx.fill();
        }

        // scale bar
        var mpp = this.metresPerPixel();
        var target = 100; var candidates = [25, 50, 100, 200, 500, 1000, 2000];
        for (var k = 0; k < candidates.length; k++) { if (candidates[k] / mpp >= 60) { target = candidates[k]; break; } }
        var bw = target / mpp;
        ctx.fillStyle = 'rgba(242,244,248,.55)'; ctx.fillRect(this.w - 16 - bw, this.h - 22, bw, 2);
        ctx.fillRect(this.w - 16 - bw, this.h - 26, 1, 6); ctx.fillRect(this.w - 17, this.h - 26, 1, 6);
        ctx.font = '600 10px "Geist Mono", monospace'; ctx.textAlign = 'right'; ctx.fillStyle = 'rgba(242,244,248,.6)';
        ctx.fillText(target >= 1000 ? (target / 1000) + ' km' : target + ' m', this.w - 16, this.h - 30);
        if (this.mouse && this.mode === 'perimeter') {
            ctx.strokeStyle = SpyTheme.rgba(brand, .6); ctx.setLineDash([4, 4]);
            ctx.beginPath(); ctx.moveTo(this.mouse[0] - 14, this.mouse[1]); ctx.lineTo(this.mouse[0] + 14, this.mouse[1]); ctx.moveTo(this.mouse[0], this.mouse[1] - 14); ctx.lineTo(this.mouse[0], this.mouse[1] + 14); ctx.stroke(); ctx.setLineDash([]);
        }
    };

    P.speedText = function (kmh) {
        if (this.units === 'mph') return Math.round(kmh * 0.621371) + ' mph';
        return Math.round(kmh) + ' km/h';
    };

    P.label = function (p, text, col, strong) {
        var ctx = this.ctx;
        ctx.font = (strong ? '700 ' : '600 ') + '10.5px "Geist Mono", monospace';
        ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
        var w = ctx.measureText(text).width + 12;
        var x = p[0] + 12, y = p[1];
        ctx.fillStyle = 'rgba(7,9,12,.82)';
        ctx.fillRect(x, y - 9, w, 18);
        ctx.fillStyle = col; ctx.fillRect(x, y - 9, 2, 18);
        ctx.fillStyle = strong ? '#F2F4F8' : 'rgba(242,244,248,.8)';
        ctx.fillText(text, x + 7, y + 0.5);
    };

    SpyMap.BOUNDS = BOUNDS;
    return SpyMap;
})();
