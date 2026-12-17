(function () {
    var $ = function (id) { return document.getElementById(id); };
    var card = $('card');
    var hideTimer = null, tickTimer = null;
    var audio = null;

    function stopAudio() {
        try { if (audio) { audio.pause(); audio = null; } } catch (e) {}
        try { if (window.speechSynthesis) window.speechSynthesis.cancel(); } catch (e) {}
    }

    function beeps(volume) {
        try {
            var Ctx = window.AudioContext || window.webkitAudioContext;
            if (!Ctx) return 0;
            var ctx = new Ctx();
            var t0 = ctx.currentTime;
            [0, 0.28].forEach(function (off) {
                var o = ctx.createOscillator(), g = ctx.createGain();
                o.type = 'square'; o.frequency.value = 880;
                g.gain.setValueAtTime(0.0001, t0 + off);
                g.gain.exponentialRampToValueAtTime(0.25 * volume, t0 + off + 0.02);
                g.gain.exponentialRampToValueAtTime(0.0001, t0 + off + 0.2);
                o.connect(g); g.connect(ctx.destination);
                o.start(t0 + off); o.stop(t0 + off + 0.22);
            });
            setTimeout(function () { try { ctx.close(); } catch (e) {} }, 900);
            return 650;
        } catch (e) { return 0; }
    }

    function speak(d, volume) {
        if (d.audio) {
            try {
                audio = new Audio('data:audio/mpeg;base64,' + d.audio);
                audio.volume = Math.max(0, Math.min(1, volume));
                audio.play().catch(function () {});
                return;
            } catch (e) {}
        }
        // no API voice: try the browser voice, otherwise the tone and the card are all there is
        try {
            if (window.speechSynthesis && d.text) {
                var u = new SpeechSynthesisUtterance(d.text);
                u.volume = Math.max(0, Math.min(1, volume));
                window.speechSynthesis.speak(u);
            }
        } catch (e) {}
    }

    function hide() {
        clearTimeout(hideTimer); clearInterval(tickTimer);
        card.classList.add('hidden');
    }

    function show(d) {
        stopAudio();
        $('who').textContent = d.who || 'UNIT';
        $('street').textContent = d.street || '';
        $('key').textContent = d.key || 'U';
        card.classList.remove('hidden', 'done');
        card.classList.remove('flash'); void card.offsetWidth; card.classList.add('flash');

        var total = (d.seconds || 60) * 1000, start = Date.now();
        clearInterval(tickTimer); clearTimeout(hideTimer);
        var bar = $('bar');
        bar.style.transform = 'scaleX(1)';
        tickTimer = setInterval(function () {
            var f = Math.max(0, 1 - (Date.now() - start) / total);
            bar.style.transform = 'scaleX(' + f + ')';
        }, 100);
        hideTimer = setTimeout(hide, total);

        var vol = typeof d.volume === 'number' ? d.volume : 0.9;
        var delay = d.tone === false ? 0 : beeps(vol);
        setTimeout(function () { speak(d, vol); }, delay);
    }

    window.addEventListener('message', function (ev) {
        var d = ev.data;
        if (!d) return;
        if (d.action === 'alert') show(d);
        else if (d.action === 'responded') {
            card.classList.add('done');
            $('bar').style.transform = 'scaleX(0)';
            clearInterval(tickTimer); clearTimeout(hideTimer);
            hideTimer = setTimeout(hide, 2500);
        } else if (d.action === 'clear') { stopAudio(); hide(); }
    });
})();
