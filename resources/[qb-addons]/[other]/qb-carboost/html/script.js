(function () {
    const app = document.getElementById('app');
    const plateValue = document.getElementById('plateValue');
    const statusLine = document.getElementById('statusLine');
    const progressFill = document.getElementById('progressFill');
    const log = document.getElementById('log');
    const stageCounter = document.getElementById('stageCounter');

    const hackPanel = document.getElementById('hackPanel');
    const hackInstructions = document.getElementById('hackInstructions');
    const hackTimerFill = document.getElementById('hackTimerFill');
    const hackGrid = document.getElementById('hackGrid');

    const pipsEl = document.getElementById('pips');
    let pips = [];
    let curStage = 0;

    function buildPips(total) {
        pipsEl.innerHTML = '';
        pips = [];
        for (let i = 0; i < total; i++) {
            const p = document.createElement('span');
            p.className = 'pip';
            pipsEl.appendChild(p);
            pips.push(p);
        }
    }

    function markPip(index, cls) {
        if (index >= 1 && pips[index - 1]) pips[index - 1].className = 'pip ' + cls;
    }

    let hackTimer = null;
    let hackTimerStart = 0;
    let hackTimerDuration = 0;
    let hackActive = false;

    function post(name, data) {
        return fetch(`https://${GetParentResourceName()}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(() => null);
    }

    function addLog(text, cls) {
        const line = document.createElement('div');
        if (cls) line.className = cls;
        line.textContent = text;
        log.appendChild(line);
        log.scrollTop = log.scrollHeight;
    }

    function clearHackTimer() {
        if (hackTimer) {
            cancelAnimationFrame(hackTimer);
            hackTimer = null;
        }
    }

    function runHackTimer(durationMs, onExpire) {
        clearHackTimer();
        hackTimerStart = performance.now();
        hackTimerDuration = durationMs;

        function tick(now) {
            const elapsed = now - hackTimerStart;
            const pct = Math.max(0, 1 - elapsed / hackTimerDuration);
            hackTimerFill.style.width = (pct * 100) + '%';
            if (elapsed >= hackTimerDuration) {
                clearHackTimer();
                onExpire();
                return;
            }
            hackTimer = requestAnimationFrame(tick);
        }
        hackTimer = requestAnimationFrame(tick);
    }

    function endHack(success) {
        if (!hackActive) return;
        hackActive = false;
        clearHackTimer();
        hackGrid.querySelectorAll('.hack-node').forEach((n) => { n.style.pointerEvents = 'none'; });
        hackInstructions.textContent = success ? 'ACCESS GRANTED' : 'ACCESS DENIED';
        hackInstructions.className = 'hack-instructions ' + (success ? 'good' : 'bad');
        post('hackResult', { success });
    }

    function startHack(cfg) {
        const nodeCount = cfg.nodeCount || 4;
        const memorizeTime = cfg.memorizeTime || 1500;
        const inputTime = cfg.inputTime || 5000;
        const flashTime = cfg.flashTime || 450;

        hackActive = true;
        hackPanel.classList.remove('hidden');
        hackGrid.innerHTML = '';
        hackTimerFill.style.width = '100%';
        hackInstructions.textContent = 'Memorize the sequence';
        hackInstructions.className = 'hack-instructions';

        // build shuffled node order, assign grid positions 0..nodeCount-1
        const positions = Array.from({ length: nodeCount }, (_, i) => i);
        const sequence = [];
        const pool = positions.slice();
        while (pool.length) {
            const idx = Math.floor(Math.random() * pool.length);
            sequence.push(pool.splice(idx, 1)[0]);
        }

        const nodes = positions.map((pos) => {
            const el = document.createElement('div');
            el.className = 'hack-node';
            el.textContent = '?';
            el.dataset.pos = pos;
            hackGrid.appendChild(el);
            return el;
        });

        let playerIndex = 0;
        let flashIndex = 0;

        function flashNext() {
            if (flashIndex >= sequence.length) {
                // sequence shown, now accept input
                nodes.forEach((n) => { n.classList.remove('lit'); n.textContent = ''; n.style.pointerEvents = 'auto'; });
                hackInstructions.textContent = 'Repeat the sequence';
                runHackTimer(inputTime, () => endHack(false));
                return;
            }
            const pos = sequence[flashIndex];
            const node = nodes[pos];
            node.classList.add('lit');
            node.textContent = flashIndex + 1;
            setTimeout(() => {
                node.classList.remove('lit');
                node.textContent = '';
                flashIndex++;
                setTimeout(flashNext, 150);
            }, flashTime);
        }

        nodes.forEach((node) => {
            node.style.pointerEvents = 'none';
            node.addEventListener('click', () => {
                if (!hackActive || playerIndex >= sequence.length) return;
                const pos = parseInt(node.dataset.pos, 10);
                if (pos === sequence[playerIndex]) {
                    node.classList.add('correct');
                    node.textContent = playerIndex + 1;
                    playerIndex++;
                    if (playerIndex >= sequence.length) {
                        endHack(true);
                    }
                } else {
                    node.classList.add('wrong');
                    endHack(false);
                }
            });
        });

        setTimeout(flashNext, 400);
    }

    window.addEventListener('message', (event) => {
        const data = event.data;
        if (!data || !data.action) return;

        if (data.action === 'open') {
            plateValue.textContent = data.plate || '-------';
            statusLine.textContent = 'Establishing link to vehicle ECU...';
            progressFill.style.width = '0%';
            hackPanel.classList.add('hidden');
            hackGrid.innerHTML = '';
            stageCounter.textContent = '';
            pipsEl.innerHTML = '';
            pips = [];
            curStage = 0;
            log.innerHTML = '';
            app.classList.remove('hidden');
        }

        if (data.action === 'progress') {
            statusLine.textContent = data.status || '';
            if (typeof data.percent === 'number') {
                progressFill.style.width = data.percent + '%';
            }
            if (data.stageIndex && data.stageTotal) {
                stageCounter.textContent = `STAGE ${data.stageIndex}/${data.stageTotal}`;
                if (pips.length !== data.stageTotal) buildPips(data.stageTotal);
                curStage = data.stageIndex;
                markPip(curStage, 'now');
            }
            hackPanel.classList.add('hidden');
        }

        if (data.action === 'startHack') {
            startHack(data);
        }

        if (data.action === 'stageResult') {
            hackPanel.classList.add('hidden');
            addLog(data.text || '', data.ok ? 'ok' : 'fail');
            markPip(curStage, data.ok ? 'ok' : 'bad');
            if (typeof data.percent === 'number') {
                progressFill.style.width = data.percent + '%';
            }
        }

        if (data.action === 'close') {
            hackActive = false;
            clearHackTimer();
            hackPanel.classList.add('hidden');
            app.classList.add('hidden');
        }
    });
})();
