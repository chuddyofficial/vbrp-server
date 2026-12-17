/* APEX SPY, the audio scope.
   A waveform and a spectrum driven by REAL voice activity (who is talking
   inside the mic's range, reported by their own client) rather than by
   the audio stream itself, which the game never exposes to the NUI. */
window.SpyScope = (function () {
    'use strict';

    function SpyScope(canvas) {
        this.c = canvas;
        this.ctx = canvas.getContext('2d');
        this.active = false;
        this.talking = 0;          // number of people talking right now
        this.energy = 0;           // smoothed 0..1
        this.bars = [];
        for (var i = 0; i < 36; i++) this.bars.push(0);
        this.phase = 0;
        this.running = false;
        this.dpr = window.devicePixelRatio || 1;
        this.level = 0;
    }
    var P = SpyScope.prototype;

    P.resize = function () {
        var r = this.c.getBoundingClientRect();
        this.w = Math.max(1, r.width); this.h = Math.max(1, r.height);
        this.c.width = Math.round(this.w * this.dpr); this.c.height = Math.round(this.h * this.dpr);
    };
    P.start = function () {
        if (this.running) return;
        this.running = true; this.resize();
        var self = this;
        var loop = function () { if (!self.running) return; self.draw(); requestAnimationFrame(loop); };
        requestAnimationFrame(loop);
    };
    P.stop = function () { this.running = false; };

    P.draw = function () {
        var ctx = this.ctx, dpr = this.dpr;
        if (this.c.clientWidth !== Math.round(this.w) || this.c.clientHeight !== Math.round(this.h)) this.resize();
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, this.w, this.h);

        // A LIVE feed always breathes on a low signal floor, like a real
        // monitored line, so the trace is never dead. Speech lifts it well
        // above that floor. With no feed at all it settles truly flat.
        var IDLE = 0.14;                      // resting ripple while listening
        var speaking = this.active && this.talking > 0;
        var target = speaking ? Math.min(1, 0.55 + 0.15 * this.talking) : (this.active ? IDLE : 0);
        this.energy += (target - this.energy) * (target > this.energy ? 0.2 : 0.12);
        var e = this.energy;
        if (!this.active && e < 0.004) e = 0;  // only a closed feed snaps flat
        // the phase keeps advancing while there is any signal, floor included
        this.phase += (0.09 + e * 0.25) * (e > 0 ? 1 : 0);
        var brand = SpyTheme.css('--brand-500'), data = SpyTheme.css('--data');
        var mid = this.h * 0.42, amp = this.h * 0.26;

        // waveform
        ctx.lineWidth = 1.8; ctx.lineJoin = 'round';
        ctx.shadowColor = brand; ctx.shadowBlur = speaking ? 14 : 0;
        ctx.strokeStyle = !this.active ? 'rgba(242,244,248,.22)' : (speaking ? brand : SpyTheme.rgba(brand, 0.5));
        ctx.beginPath();
        var n = Math.floor(this.w / 3);
        for (var i = 0; i <= n; i++) {
            var x = i / n * this.w;
            var env = Math.sin(i / n * Math.PI);
            var v = Math.sin(i * 0.21 + this.phase) * 0.55 + Math.sin(i * 0.53 - this.phase * 1.7) * 0.3 + Math.sin(i * 1.31 + this.phase * 2.3) * 0.15;
            // every wobble scales with energy, so at rest the line is dead flat
            var noise = (Math.random() - 0.5) * 0.25 * e;
            var y = mid + (v * env + noise) * e * amp;
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        ctx.stroke();
        ctx.shadowBlur = 0;

        // centre line
        ctx.strokeStyle = 'rgba(242,244,248,.08)'; ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, mid); ctx.lineTo(this.w, mid); ctx.stroke();

        // spectrum
        var bw = this.w / this.bars.length;
        var base = this.h - 12, bh = this.h * 0.24;
        for (var b = 0; b < this.bars.length; b++) {
            var shape = Math.exp(-Math.pow((b - this.bars.length * 0.3) / (this.bars.length * 0.32), 2));
            var t = e * (0.35 + 0.65 * shape) * (0.6 + Math.random() * 0.4);
            this.bars[b] += (t - this.bars[b]) * 0.3;
            var hgt = Math.max(2, this.bars[b] * bh);
            ctx.fillStyle = b % 6 === 0 ? SpyTheme.rgba(data, 0.9) : SpyTheme.rgba(brand, 0.35 + 0.55 * this.bars[b]);
            ctx.fillRect(b * bw + 2, base - hgt, bw - 4, hgt);
        }
        this.level = e;
    };

    return SpyScope;
})();
