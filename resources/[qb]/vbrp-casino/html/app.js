(() => {
    const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-casino';
    const $ = (id) => document.getElementById(id);
    const content = $('content');
    const messageLine = $('message');

    let data = null;
    let chips = 0;
    let money = { cash: 0, bank: 0 };
    let busy = false;
    let timers = [];

    const fmt = (n) => Math.round(n).toLocaleString('en-US');

    function post(name, body) {
        return fetch(`https://${resource}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {}),
        }).then((r) => r.json()).catch(() => ({ success: false, message: 'No response from the casino.' }));
    }

    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined) node.textContent = text;
        return node;
    }

    function say(text, kind) {
        messageLine.textContent = text || '';
        messageLine.className = 'message' + (kind ? ' ' + kind : '');
    }

    function setChips(value) {
        chips = value;
        const box = $('chip-balance');
        box.replaceChildren(document.createTextNode('Chips '), el('b', '', fmt(chips)));
    }

    function later(fn, ms) {
        const id = setTimeout(fn, ms);
        timers.push(id);
        return id;
    }

    function clearTimers() {
        timers.forEach(clearTimeout);
        timers = [];
    }

    /** A number input with quick-fill buttons. */
    function amountField(label, initial, quicks, onChange) {
        const wrap = el('div');
        wrap.appendChild(el('div', 'label', label));
        const input = document.createElement('input');
        input.type = 'number';
        input.min = '1';
        input.step = '1';
        input.value = String(initial);
        input.addEventListener('input', () => onChange && onChange());
        wrap.appendChild(input);

        const quick = el('div', 'quick');
        quicks.forEach((q) => {
            const b = el('button', '', q.label);
            b.addEventListener('click', () => {
                input.value = String(q.value());
                if (onChange) onChange();
            });
            quick.appendChild(b);
        });
        wrap.appendChild(quick);
        return { wrap, input, value: () => Math.floor(Number(input.value) || 0) };
    }

    /* ------------------------------------------------------------------ cashier */

    function renderCashier() {
        const cfg = data.limits.cashier;
        const grid = el('div', 'two-col');

        // buy
        const buyCard = el('div', 'card');
        buyCard.appendChild(el('h2', '', 'Buy chips'));
        const buyCost = el('div', 'note');
        const buyAmount = amountField('Chips', 100, [100, 500, 1000, 5000].map((n) => ({ label: fmt(n), value: () => n })), updateBuy);
        buyCard.appendChild(buyAmount.wrap);

        const accountWrap = el('div');
        accountWrap.style.marginTop = '12px';
        accountWrap.appendChild(el('div', 'label', 'Pay with'));
        const account = document.createElement('select');
        accountWrap.appendChild(account);
        buyCard.appendChild(accountWrap);
        buyCard.appendChild(buyCost);

        const buyBtn = el('button', 'btn primary', 'Buy chips');
        buyBtn.style.marginTop = '12px';
        buyBtn.style.width = '100%';
        buyCard.appendChild(buyBtn);

        function fillAccounts() {
            const previous = account.value;
            account.replaceChildren();
            Object.keys(cfg.accounts).filter((k) => cfg.accounts[k]).forEach((k) => {
                const o = document.createElement('option');
                o.value = k;
                o.textContent = `${k === 'cash' ? 'Cash' : 'Bank'} ($${fmt(money[k] || 0)})`;
                account.appendChild(o);
            });
            if (previous) account.value = previous;
        }
        function updateBuy() {
            buyCost.textContent = `Cost: $${fmt(buyAmount.value() * cfg.buyPrice)}`;
        }
        fillAccounts();
        updateBuy();

        buyBtn.addEventListener('click', async () => {
            if (busy) return;
            busy = true;
            const result = await post('buyChips', { amount: buyAmount.value(), account: account.value });
            busy = false;
            say(result.message, result.success ? 'ok' : 'bad');
            if (result.success) { setChips(result.chips); money = result.money; fillAccounts(); }
        });

        // cash out
        const sellCard = el('div', 'card');
        sellCard.appendChild(el('h2', '', 'Cash out'));
        const sellValue = el('div', 'note');
        const sellAmount = amountField('Chips', Math.max(1, Math.min(chips, 100)),
            [{ label: 'All', value: () => chips }, { label: 'Half', value: () => Math.floor(chips / 2) }], updateSell);
        sellCard.appendChild(sellAmount.wrap);
        sellCard.appendChild(sellValue);

        const sellBtn = el('button', 'btn primary', 'Cash out');
        sellBtn.style.marginTop = '12px';
        sellBtn.style.width = '100%';
        sellCard.appendChild(sellBtn);

        function updateSell() {
            sellValue.textContent = `You receive: $${fmt(Math.floor(sellAmount.value() * cfg.sellPrice))} cash`;
        }
        updateSell();

        sellBtn.addEventListener('click', async () => {
            if (busy) return;
            busy = true;
            const result = await post('sellChips', { amount: sellAmount.value() });
            busy = false;
            say(result.message, result.success ? 'ok' : 'bad');
            if (result.success) { setChips(result.chips); money = result.money; fillAccounts(); updateSell(); }
        });

        grid.appendChild(buyCard);
        grid.appendChild(sellCard);
        content.appendChild(grid);
        content.appendChild(el('div', 'note', `1 chip costs $${cfg.buyPrice} and cashes out at $${cfg.sellPrice}.`));
    }

    /* -------------------------------------------------------------------- slots */

    const SLOT_LABEL = { seven: '7', bar: 'BAR', bell: 'BELL', plum: 'PLUM', lemon: 'LEMON', cherry: 'CHERRY' };

    function renderSlots() {
        const cfg = data.limits.slots;
        const symbols = Object.keys(SLOT_LABEL);

        const reelBox = el('div', 'reels');
        const reels = [0, 1, 2].map(() => {
            const r = el('div', 'reel', '?');
            reelBox.appendChild(r);
            return r;
        });
        content.appendChild(reelBox);

        const resultLine = el('div', 'result-line');
        content.appendChild(resultLine);

        const bet = amountField(`Bet (${fmt(cfg.min)} to ${fmt(cfg.max)} chips)`, cfg.min,
            [cfg.min, cfg.min * 5, cfg.min * 10, cfg.max].map((n) => ({ label: fmt(n), value: () => n })));
        const spinBtn = el('button', 'btn primary', 'Spin');
        const row = el('div', 'row');
        row.appendChild(bet.wrap);
        row.appendChild(spinBtn);
        row.style.alignItems = 'start';
        content.appendChild(row);

        const pays = el('div', 'paytable');
        symbols.forEach((s) => {
            const cell = el('div');
            cell.appendChild(el('span', '', `3 x ${SLOT_LABEL[s]}`));
            cell.appendChild(el('b', '', `x${cfg.pays[s]}`));
            pays.appendChild(cell);
        });
        const two = el('div');
        two.appendChild(el('span', '', '2 x CHERRY'));
        two.appendChild(el('b', '', `x${cfg.twoCherries}`));
        pays.appendChild(two);
        content.appendChild(pays);

        function show(reel, symbol) {
            reel.textContent = SLOT_LABEL[symbol];
            reel.className = 'reel sym-' + symbol;
        }

        spinBtn.addEventListener('click', async () => {
            if (busy) return;
            busy = true;
            spinBtn.disabled = true;
            resultLine.textContent = '';
            resultLine.className = 'result-line';

            const spinning = [true, true, true];
            const ticker = setInterval(() => {
                reels.forEach((r, i) => {
                    if (spinning[i]) {
                        r.textContent = SLOT_LABEL[symbols[Math.floor(Math.random() * symbols.length)]];
                        r.className = 'reel spin';
                    }
                });
            }, 70);
            timers.push(ticker);

            const started = Date.now();
            const result = await post('spin', { bet: bet.value() });
            const wait = Math.max(0, 900 - (Date.now() - started));

            later(() => {
                if (!result.success) {
                    clearInterval(ticker);
                    reels.forEach((r) => { r.textContent = '?'; r.className = 'reel'; });
                    say(result.message, 'bad');
                    busy = false;
                    spinBtn.disabled = false;
                    return;
                }

                result.reels.forEach((symbol, i) => later(() => { spinning[i] = false; show(reels[i], symbol); }, i * 280));
                later(() => {
                    clearInterval(ticker);
                    setChips(result.chips);
                    if (result.win > 0) {
                        resultLine.textContent = `You win ${fmt(result.win)} chips (x${result.multiplier})`;
                        resultLine.className = 'result-line win';
                    } else {
                        resultLine.textContent = 'No win';
                    }
                    say('', '');
                    busy = false;
                    spinBtn.disabled = false;
                }, 3 * 280 + 120);
            }, wait);
        });
    }

    /* ---------------------------------------------------------------- blackjack */

    const RANKS = ['', 'A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'];
    const SUITS = ['', '♠', '♥', '♦', '♣'];
    const OUTCOMES = { win: 'You win', blackjack: 'Blackjack', push: 'Push', lose: 'Dealer wins', bust: 'Bust' };

    function cardNode(card) {
        const red = card.suit === 2 || card.suit === 3;
        const node = el('div', 'playing-card' + (red ? ' red' : ''));
        node.appendChild(el('span', '', RANKS[card.rank]));
        node.appendChild(el('span', 'suit', SUITS[card.suit]));
        return node;
    }

    function renderBlackjack() {
        const cfg = data.limits.blackjack;

        const table = el('div', 'table');
        const dealerHand = el('div', 'hand');
        const dealerLabel = el('div', 'who', 'Dealer');
        const dealerCards = el('div', 'cards');
        dealerHand.append(dealerLabel, dealerCards);

        const playerHand = el('div', 'hand');
        const playerLabel = el('div', 'who', 'You');
        const playerCards = el('div', 'cards');
        playerHand.append(playerLabel, playerCards);

        const outcome = el('div', 'outcome');
        table.append(dealerHand, playerHand, outcome);
        content.appendChild(table);

        const controls = el('div');
        controls.style.marginTop = '14px';
        content.appendChild(controls);

        function draw(state) {
            dealerCards.replaceChildren(...state.dealer.map(cardNode));
            if (state.hidden) dealerCards.appendChild(el('div', 'playing-card back'));
            dealerLabel.textContent = state.dealerValue != null ? `Dealer (${state.dealerValue})` : 'Dealer';
            playerCards.replaceChildren(...state.player.map(cardNode));
            playerLabel.textContent = `You (${state.playerValue}), bet ${fmt(state.bet)}`;
        }

        function showBetControls() {
            controls.replaceChildren();
            const bet = amountField(`Bet (${fmt(cfg.min)} to ${fmt(cfg.max)} chips)`, cfg.min,
                [cfg.min, cfg.min * 2, cfg.min * 10, cfg.max].map((n) => ({ label: fmt(n), value: () => n })));
            const deal = el('button', 'btn primary', 'Deal');
            const row = el('div', 'row');
            row.style.alignItems = 'start';
            row.append(bet.wrap, deal);
            controls.appendChild(row);

            deal.addEventListener('click', async () => {
                if (busy) return;
                busy = true;
                const result = await post('blackjackDeal', { bet: bet.value() });
                busy = false;
                if (!result.success) return say(result.message, 'bad');
                say('', '');
                outcome.textContent = '';
                setChips(result.chips);
                handleState(result.state);
            });
        }

        function showActions(state) {
            controls.replaceChildren();
            const actions = el('div', 'actions');
            const make = (label, action, primary) => {
                const b = el('button', 'btn' + (primary ? ' primary' : ''), label);
                b.addEventListener('click', async () => {
                    if (busy) return;
                    busy = true;
                    const result = await post('blackjackAction', { action });
                    busy = false;
                    if (!result.success) return say(result.message, 'bad');
                    say('', '');
                    setChips(result.chips);
                    handleState(result.state);
                });
                return b;
            };
            actions.append(make('Hit', 'hit', true), make('Stand', 'stand'));
            if (state.canDouble) actions.appendChild(make('Double', 'double'));
            controls.appendChild(actions);
        }

        function handleState(state) {
            draw(state);
            if (state.finished) {
                const net = state.payout - state.bet;
                outcome.textContent = `${OUTCOMES[state.outcome] || ''}. ` + (state.payout > 0
                    ? `Returned ${fmt(state.payout)} chips (${net >= 0 ? '+' : ''}${fmt(net)}).`
                    : `Lost ${fmt(state.bet)} chips.`);
                showBetControls();
            } else {
                showActions(state);
            }
        }

        showBetControls();
    }

    /* ----------------------------------------------------------------- roulette */

    const RED_NUMBERS = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);
    const colorOf = (n) => (n === 0 ? 'green' : RED_NUMBERS.has(n) ? 'red' : 'black');

    function renderRoulette() {
        const cfg = data.limits.roulette;
        const denominations = [10, 50, 100, 500, 1000].filter((d) => d >= cfg.min && d <= cfg.max);
        let denom = denominations[0] || cfg.min;
        const bets = new Map();      // key "type:value" -> { type, value, amount }
        let lastBets = [];

        const board = el('div', 'board');
        const main = el('div', 'grid-main');
        board.appendChild(main);
        content.appendChild(board);

        const cellFor = new Map();   // key -> cell element

        function keyOf(type, value) { return `${type}:${value == null ? '' : value}`; }

        function addBet(type, value) {
            const key = keyOf(type, value);
            const current = bets.get(key) ? bets.get(key).amount : 0;
            if (current + denom > cfg.max) return say(`The limit per bet is ${fmt(cfg.max)} chips.`, 'bad');
            if (total() + denom > cfg.total) return say(`The table limit is ${fmt(cfg.total)} chips per spin.`, 'bad');
            if (total() + denom > chips) return say('You do not have enough chips.', 'bad');
            say('', '');
            bets.set(key, { type, value, amount: current + denom });
            refresh();
        }

        function removeBet(type, value) {
            const key = keyOf(type, value);
            const existing = bets.get(key);
            if (!existing) return;
            if (existing.amount - denom >= cfg.min) existing.amount -= denom;
            else bets.delete(key);
            refresh();
        }

        function makeCell(label, type, value, cls, style) {
            const cell = el('div', 'cell ' + (cls || ''), label);
            if (style) Object.assign(cell.style, style);
            cell.addEventListener('click', () => addBet(type, value));
            cell.addEventListener('contextmenu', (e) => { e.preventDefault(); removeBet(type, value); });
            cellFor.set(keyOf(type, value), cell);
            return cell;
        }

        // zero, then three rows of twelve, then the column bets
        main.appendChild(makeCell('0', 'straight', 0, 'green', { gridColumn: '1', gridRow: '1 / span 3' }));
        for (let col = 1; col <= 12; col++) {
            [3, 2, 1].forEach((offset, rowIndex) => {
                const n = col * 3 - (3 - offset);
                main.appendChild(makeCell(String(n), 'straight', n, colorOf(n), { gridColumn: String(col + 1), gridRow: String(rowIndex + 1) }));
            });
        }
        [3, 2, 1].forEach((columnNo, rowIndex) => {
            main.appendChild(makeCell('2:1', 'column', columnNo, 'outside', { gridColumn: '14', gridRow: String(rowIndex + 1) }));
        });

        const dozens = el('div', 'outside-row three');
        dozens.append(
            makeCell('1st 12', 'dozen', 1, 'outside'),
            makeCell('2nd 12', 'dozen', 2, 'outside'),
            makeCell('3rd 12', 'dozen', 3, 'outside'));
        const evens = el('div', 'outside-row six');
        evens.append(
            makeCell('1-18', 'low', null, 'outside'),
            makeCell('EVEN', 'even', null, 'outside'),
            makeCell('RED', 'red', null, 'red'),
            makeCell('BLACK', 'black', null, 'black'),
            makeCell('ODD', 'odd', null, 'outside'),
            makeCell('19-36', 'high', null, 'outside'));
        board.append(dozens, evens);

        const chipRow = el('div', 'chip-select');
        chipRow.appendChild(el('span', 'label', 'Chip'));
        const chipButtons = denominations.map((d) => {
            const b = el('button', 'chip-btn' + (d === denom ? ' active' : ''), fmt(d));
            b.addEventListener('click', () => {
                denom = d;
                chipButtons.forEach((x, i) => x.classList.toggle('active', denominations[i] === d));
            });
            chipRow.appendChild(b);
            return b;
        });
        const totalLabel = el('div', 'note');
        totalLabel.style.marginLeft = 'auto';
        chipRow.appendChild(totalLabel);
        content.appendChild(chipRow);

        const actions = el('div', 'actions');
        const clearBtn = el('button', 'btn', 'Clear');
        const rebetBtn = el('button', 'btn', 'Rebet');
        const spinBtn = el('button', 'btn primary', 'Spin');
        actions.append(clearBtn, rebetBtn, spinBtn);
        content.appendChild(actions);
        content.appendChild(el('div', 'note', 'Click a spot to add a chip, right-click to take one back. Single zero wheel: numbers pay 35 to 1.'));

        const result = el('div', 'spin-result');
        content.appendChild(result);

        function total() {
            let sum = 0;
            bets.forEach((b) => { sum += b.amount; });
            return sum;
        }

        function refresh() {
            cellFor.forEach((cell) => { const old = cell.querySelector('.stack'); if (old) old.remove(); });
            bets.forEach((bet, key) => {
                const cell = cellFor.get(key);
                if (cell) cell.appendChild(el('span', 'stack', fmt(bet.amount)));
            });
            totalLabel.textContent = `Total bet: ${fmt(total())} chips`;
            spinBtn.disabled = busy || bets.size === 0;
            rebetBtn.disabled = busy || lastBets.length === 0;
        }

        clearBtn.addEventListener('click', () => { bets.clear(); refresh(); });
        rebetBtn.addEventListener('click', () => {
            bets.clear();
            lastBets.forEach((b) => bets.set(keyOf(b.type, b.value), { ...b }));
            refresh();
        });

        spinBtn.addEventListener('click', async () => {
            if (busy || bets.size === 0) return;
            busy = true;
            spinBtn.disabled = true;
            result.replaceChildren();

            const sent = Array.from(bets.values()).map((b) => ({ ...b }));
            const pocket = el('div', 'pocket black', '?');
            result.appendChild(pocket);

            const ticker = setInterval(() => {
                const n = Math.floor(Math.random() * 37);
                pocket.textContent = String(n);
                pocket.className = 'pocket ' + colorOf(n);
            }, 70);
            timers.push(ticker);

            const started = Date.now();
            const reply = await post('rouletteSpin', { bets: sent.map(({ type, value, amount }) => ({ type, value, amount })) });
            const wait = Math.max(0, 1400 - (Date.now() - started));

            later(() => {
                clearInterval(ticker);
                busy = false;
                if (!reply.success) {
                    result.replaceChildren();
                    say(reply.message, 'bad');
                    return refresh();
                }
                pocket.textContent = String(reply.number);
                pocket.className = 'pocket ' + reply.color;
                const note = el('div', '', reply.payout > 0
                    ? `Won: returned ${fmt(reply.payout)} chips on ${fmt(reply.bet)} bet (${reply.payout - reply.bet >= 0 ? '+' : ''}${fmt(reply.payout - reply.bet)})`
                    : `No win. Lost ${fmt(reply.bet)} chips.`);
                note.style.fontWeight = '600';
                if (reply.payout > 0) note.style.color = 'var(--gold)';
                result.appendChild(note);
                setChips(reply.chips);
                lastBets = sent;
                bets.clear();
                say('', '');
                refresh();
            }, wait);
        });

        refresh();
    }

    /* ------------------------------------------------------------------ chrome */

    const TITLES = { cashier: 'Chip cashier', slots: 'Slot machine', blackjack: 'Blackjack', roulette: 'Roulette' };

    function openUi(payload) {
        data = payload;
        money = payload.money || { cash: 0, bank: 0 };
        busy = false;
        clearTimers();
        content.replaceChildren();
        say('', '');
        setChips(payload.chips || 0);
        $('station-type').textContent = TITLES[payload.type] || '';
        $('station-label').textContent = payload.label || '';

        if (payload.type === 'cashier') renderCashier();
        else if (payload.type === 'slots') renderSlots();
        else if (payload.type === 'blackjack') renderBlackjack();
        else if (payload.type === 'roulette') renderRoulette();

        $('app').classList.remove('hidden');
    }

    function closeUi() {
        clearTimers();
        $('app').classList.add('hidden');
        content.replaceChildren();
        data = null;
    }

    window.addEventListener('message', (event) => {
        const msg = event.data;
        if (msg.action === 'open') openUi(msg.data);
        else if (msg.action === 'close') closeUi();
    });

    $('close').addEventListener('click', () => post('close'));
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') post('close'); });
})();
