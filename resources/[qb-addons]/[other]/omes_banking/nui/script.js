// Vice Beach Bank UI. Plain JavaScript (no React / Babel / CDN). Same NUI contract as the original OMES screen:
//   Lua -> UI  (message.type): openBank, closeBank, updateBankingData, updateTransactions, pinSetupSuccess,
//                              showPinEntry, pinVerificationSuccess, pinVerificationFailed, savingsAccountClosed
//   UI -> Lua  (POST https://<resource>/<name>): closeBank, deposit, withdraw, transfer, transferBetweenAccounts,
//                              openSavingsAccount, closeSavingsAccount, setupPin, verifyPin, closePinEntry,
//                              clearAllTransactions, getPlayerData
(function () {
    "use strict";

    var root = document.getElementById("app");
    var toasts = document.getElementById("toasts");

    var S = {
        visible: false, atm: false, tab: "overview", bankName: "Vice Beach Bank",
        player: {}, tx: [], hist: [], t: {},
        filter: "all", sort: "new", search: "",
        inp: {}, sv: "to-savings", modal: null,
        pin: { step: "set", first: "", cur: "", err: "" },
        entry: { open: false, value: "", err: "" },
        pending: null,
    };

    // ---------- helpers ----------
    function esc(s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); }
    function tr(key, fb) { return (S.t && S.t[key]) || fb || key; }
    function money(n) { return new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 }).format(Number(n) || 0); }
    function num(n) { return Math.floor(Number(n) || 0); }
    function post(name, body) {
        return fetch("https://" + GetParentResourceName() + "/" + name, {
            method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body || {}),
        });
    }
    function parseDate(v) {
        if (v == null) return null;
        var d = typeof v === "string" && v.indexOf(" ") > 0 ? new Date(v.replace(" ", "T")) : new Date(v);
        return isNaN(d.getTime()) ? null : d;
    }
    function fmtDate(v) {
        var d = parseDate(v);
        if (!d) return { date: "", time: "" };
        return {
            date: d.toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" }),
            time: d.toLocaleTimeString("en-US", { hour: "2-digit", minute: "2-digit", hour12: false }),
        };
    }

    var ICON = {
        home: "M12 3l9 8h-3v9h-5v-6h-2v6H6v-9H3z",
        down: "M11 3h2v11.2l4.6-4.6L19 11l-7 7-7-7 1.4-1.4 4.6 4.6z",
        up: "M13 21h-2V9.8l-4.6 4.6L5 13l7-7 7 7-1.4 1.4-4.6-4.6z",
        send: "M2 21l21-9L2 3v7l15 2-15 2z",
        history: "M13 3a9 9 0 1 0 9 9h-2a7 7 0 1 1-7-7V3zm-1.5 4h1.8v5l4 2.3-.9 1.5-4.9-2.9z",
        coin: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm1 15.5V19h-2v-1.5c-1.6-.3-2.7-1.2-2.8-2.7h2c.1.6.7 1 1.6 1 1 0 1.6-.4 1.6-1 0-.7-.5-.9-1.9-1.3-1.6-.4-3.2-1-3.2-2.8 0-1.3 1-2.2 2.7-2.5V6.5h2v1.5c1.4.3 2.4 1.1 2.5 2.5h-2c-.1-.5-.6-.9-1.4-.9-.9 0-1.4.4-1.4.9 0 .6.5.8 1.8 1.2 1.7.5 3.3 1 3.3 2.9 0 1.4-1.1 2.3-2.8 2.5z",
        lock: "M12 2a5 5 0 0 0-5 5v3H6v11h12V10h-1V7a5 5 0 0 0-5-5zm-3 5a3 3 0 1 1 6 0v3H9V7z",
        x: "M18.3 5.7L12 12l6.3 6.3-1.4 1.4L10.6 13.4l-6.3 6.3-1.4-1.4L9.2 12 2.9 5.7l1.4-1.4 6.3 6.3 6.3-6.3z",
        swap: "M7 7h11l-3-3 1.4-1.4L22 8l-5.6 5.4L15 12l3-3H7zm10 10H6l3 3-1.4 1.4L2 16l5.6-5.4L9 12l-3 3h11z",
        trash: "M9 3h6l1 2h4v2H4V5h4zM6 9h12l-1 12H7z",
        back: "M22 5H9l-7 7 7 7h13zM18.6 15.2l-1.4 1.4-2.7-2.7-2.7 2.7-1.4-1.4 2.7-2.7-2.7-2.7 1.4-1.4 2.7 2.7 2.7-2.7 1.4 1.4-2.7 2.7z",
        shield: "M12 2L4 5v6c0 5 3.4 9.7 8 11 4.6-1.3 8-6 8-11V5zm-1 14l-3.5-3.5 1.4-1.4L11 13.2l4.1-4.1 1.4 1.4z",
        card: "M3 5h18a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1zm0 4v2h18V9zm2 6v2h5v-2z",
    };
    function ic(name, cls) { return '<svg class="ic ' + (cls || "") + '" viewBox="0 0 24 24" aria-hidden="true"><path d="' + ICON[name] + '"/></svg>'; }

    var TYPES = {
        deposit: { label: "Deposit", icon: "down", dir: 1 },
        withdrawal: { label: "Withdrawal", icon: "up", dir: -1 },
        transfer_in: { label: "Transfer received", icon: "send", dir: 1 },
        transfer_out: { label: "Transfer sent", icon: "send", dir: -1 },
        fee: { label: "Fee", icon: "coin", dir: -1 },
        savings_deposit: { label: "To savings", icon: "coin", dir: 0 },
        savings_withdrawal: { label: "From savings", icon: "coin", dir: 0 },
        savings_opened: { label: "Savings opened", icon: "coin", dir: 0 },
        account_transfer: { label: "Between accounts", icon: "swap", dir: 0 },
    };
    function typeInfo(t) { return TYPES[t] || { label: String(t || "Transaction"), icon: "coin", dir: 0 }; }
    function signed(t) {
        var d = typeInfo(t.type).dir, a = Math.abs(Number(t.amount) || 0);
        return d === 0 ? 0 : d < 0 ? -a : a; // account moves (savings) are neutral: shown unsigned
    }

    // ---------- derived data ----------
    function last7(list) {
        var cut = Date.now() - 7 * 86400000, inn = 0, out = 0, count = 0;
        list.forEach(function (t) {
            var d = parseDate(t.date);
            if (d && d.getTime() < cut) return;
            count++;
            var s = signed(t);
            if (s > 0) inn += s; else if (s < 0) out += -s;
        });
        return { inn: inn, out: out, count: count };
    }

    function chartSvg(hist) {
        var pts = (hist || []).map(function (h) { return { d: h.date, v: Number(h.balance) || 0 }; });
        if (pts.length < 2) return '<div class="empty">Not enough activity yet</div>';
        var W = 600, H = 190, pad = 26;
        var min = Math.min.apply(null, pts.map(function (p) { return p.v; })), max = Math.max.apply(null, pts.map(function (p) { return p.v; }));
        if (max === min) { max += 1; min -= 1; }
        var x = function (i) { return pad + (i / (pts.length - 1)) * (W - pad * 2); };
        var y = function (v) { return H - pad - ((v - min) / (max - min)) * (H - pad * 2); };
        var line = pts.map(function (p, i) { return (i ? "L" : "M") + x(i).toFixed(1) + " " + y(p.v).toFixed(1); }).join(" ");
        var area = line + " L" + x(pts.length - 1).toFixed(1) + " " + (H - pad) + " L" + x(0).toFixed(1) + " " + (H - pad) + " Z";
        var labels = pts.map(function (p, i) {
            var d = parseDate(p.d); var l = d ? d.toLocaleDateString("en-US", { weekday: "short" }) : "";
            return '<text x="' + x(i).toFixed(1) + '" y="' + (H - 6) + '" text-anchor="middle">' + esc(l) + "</text>";
        }).join("");
        var dots = pts.map(function (p, i) { return '<circle cx="' + x(i).toFixed(1) + '" cy="' + y(p.v).toFixed(1) + '" r="4"><title>' + esc(money(p.v)) + "</title></circle>"; }).join("");
        return '<svg class="chart" viewBox="0 0 ' + W + " " + H + '" preserveAspectRatio="none">' +
            '<defs><linearGradient id="cg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff4f9e" stop-opacity=".45"/><stop offset="1" stop-color="#ff4f9e" stop-opacity="0"/></linearGradient>' +
            '<linearGradient id="cl" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#ff4f9e"/><stop offset="1" stop-color="#2fd8ee"/></linearGradient></defs>' +
            '<g class="grid">' + [0, 1, 2, 3].map(function (i) { var yy = pad + i * ((H - pad * 2) / 3); return '<line x1="' + pad + '" y1="' + yy.toFixed(1) + '" x2="' + (W - pad) + '" y2="' + yy.toFixed(1) + '"/>'; }).join("") + "</g>" +
            '<path d="' + area + '" fill="url(#cg)"/><path d="' + line + '" fill="none" stroke="url(#cl)" stroke-width="3.5" stroke-linejoin="round" stroke-linecap="round"/>' +
            '<g class="dots">' + dots + '</g><g class="labels">' + labels + "</g></svg>";
    }

    // Small SVG sparkline of the running balance across the latest transactions (oldest on the left).
    function spark(list) {
        var rows = (list || []).slice(0, 14).reverse().filter(function (t) { return signed(t) !== 0; });
        if (rows.length < 2) return "";
        var run = 0, pts = rows.map(function (t) { run += signed(t); return run; });
        var W = 220, H = 48, min = Math.min.apply(null, pts), max = Math.max.apply(null, pts);
        if (max === min) { max += 1; min -= 1; }
        var xy = pts.map(function (v, i) { return [(i / (pts.length - 1)) * (W - 8) + 4, H - 6 - ((v - min) / (max - min)) * (H - 12)]; });
        var line = xy.map(function (p, i) { return (i ? "L" : "M") + p[0].toFixed(1) + " " + p[1].toFixed(1); }).join(" ");
        var up = pts[pts.length - 1] >= pts[0], col = up ? "#4ade80" : "#ff6a7a", lp = xy[xy.length - 1];
        return '<svg class="spark" viewBox="0 0 ' + W + " " + H + '" preserveAspectRatio="none"><path d="' + line + " L" + lp[0].toFixed(1) + " " + H + " L" + xy[0][0].toFixed(1) + " " + H + ' Z" fill="' + col + '" fill-opacity=".14"/>' +
            '<path d="' + line + '" fill="none" stroke="' + col + '" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="' + lp[0].toFixed(1) + '" cy="' + lp[1].toFixed(1) + '" r="3.5" fill="#fff" stroke="' + col + '" stroke-width="2"/></svg>';
    }

    // Balance cards: checking always, savings when the server supports it.
    function acctCards() {
        var p = S.player, out = '<div class="acards"><div class="acard c1"><span class="al">' + ic("card") + " Checking</span><b>" + esc(money(p.balance)) + "</b><em>" + esc(p.accountNumber || "") + "</em></div>";
        if (p.allowSavingsAccounts) {
            out += '<div class="acard c2"><span class="al">' + ic("coin") + " Savings</span><b>" + esc(p.hasSavingsAccount ? money(p.savingsBalance) : "Not opened") + "</b><em>" + esc(p.hasSavingsAccount ? (p.savingsAccountNumber || "") : "Open one in the Savings tab") + "</em></div>";
        }
        return out + "</div>";
    }

    // ---------- pieces ----------
    function bankCard() {
        var p = S.player, acct = String(p.accountNumber || "").slice(-4) || "0000";
        return '<div class="vcard"><img class="vcard-badge" src="assets/badge.png" alt="">' +
            '<div class="vc-top"><span class="vc-bank">' + esc(S.bankName) + '</span><span class="vc-type">DEBIT</span></div>' +
            '<div class="vc-chip"></div>' +
            '<div class="vc-num">&bull;&bull;&bull;&bull; &bull;&bull;&bull;&bull; &bull;&bull;&bull;&bull; ' + esc(acct) + "</div>" +
            '<div class="vc-bot"><div><span>CARD HOLDER</span><b>' + esc(p.name || "Unknown") + "</b></div><div class=\"rt\"><span>BALANCE</span><b>" + esc(money(p.balance)) + "</b></div></div></div>";
    }

    function txRow(t) {
        var ti = typeInfo(t.type), s = signed(t), cls = s > 0 ? "in" : s < 0 ? "out" : "neu", d = fmtDate(t.date);
        var amt = s === 0 ? money(Math.abs(Number(t.amount) || 0)) : (s > 0 ? "+" : "-") + money(Math.abs(s));
        return '<div class="tx ' + cls + '"><span class="tx-ic">' + ic(ti.icon) + '</span><div class="tx-main"><b>' + esc(t.description || ti.label) +
            "</b><span>" + esc(ti.label) + (d.date ? " &middot; " + esc(d.date) + " " + esc(d.time) : "") + '</span></div><span class="tx-amt">' + esc(amt) + "</span></div>";
    }

    function amountField(id, ph) {
        var v = S.inp[id] ? Number(S.inp[id]).toLocaleString("en-US") : "";
        return '<label class="field"><span class="cur">$</span><input data-in="' + id + '" inputmode="numeric" autocomplete="off" placeholder="' + esc(ph || tr("enter_amount", "Enter amount")) + '" value="' + esc(v) + '"></label>';
    }
    function quickChips(id, list, max) {
        return '<div class="chips">' + list.map(function (a) {
            var dis = max != null && a > max ? " disabled" : "";
            return '<button type="button" class="chip" data-act="quick:' + id + ":" + a + '"' + dis + ">" + money(a) + "</button>";
        }).join("") + "</div>";
    }

    // ---------- tab bodies ----------
    function viewOverview() {
        var p = S.player, st = last7(S.tx), h = S.hist || [];
        var first = h.length ? Number(h[0].balance) || 0 : 0, lastB = h.length ? Number(h[h.length - 1].balance) || 0 : 0;
        var diff = lastB - first, trend = h.length > 1 ? '<span class="trend ' + (diff >= 0 ? "up" : "down") + '">' + (diff >= 0 ? "+" : "-") + money(Math.abs(diff)) + " this week</span>" : "";
        var recent = S.tx.slice(0, 5).map(txRow).join("") || '<div class="empty">No transactions yet</div>';
        return '<div class="grid2">' +
            '<div class="col">' + bankCard() +
            '<div class="panel"><div class="ph"><h3>Quick actions</h3></div><div class="qa">' +
            '<button class="qbtn" data-act="tab:deposit">' + ic("down") + "<span>" + esc(tr("deposit", "Deposit")) + "</span></button>" +
            '<button class="qbtn" data-act="tab:withdraw">' + ic("up") + "<span>" + esc(tr("withdraw", "Withdraw")) + "</span></button>" +
            '<button class="qbtn" data-act="tab:transfer">' + ic("send") + "<span>" + esc(tr("transfer", "Transfer")) + "</span></button></div></div></div>" +
            '<div class="col">' +
            '<div class="panel bal"><span class="lbl">' + esc(tr("account_balance", "Account balance")) + '</span><div class="big">' + esc(money(p.balance)) + "</div>" + trend + spark(S.tx) + acctCards() +
            '<div class="stats"><div><span>Money in (7d)</span><b class="g">' + esc(money(st.inn)) + "</b></div><div><span>Money out (7d)</span><b class=\"r\">" + esc(money(st.out)) + "</b></div><div><span>Transactions</span><b>" + st.count + "</b></div></div></div>" +
            '<div class="panel"><div class="ph"><h3>Balance, last 7 days</h3></div>' + chartSvg(h) + "</div></div></div>" +
            '<div class="panel"><div class="ph"><h3>Recent activity</h3><button class="link" data-act="tab:history">View all</button></div><div class="txlist">' + recent + "</div></div>";
    }

    function viewDeposit() {
        return '<div class="panel narrow"><div class="ph"><h3>' + esc(tr("deposit", "Deposit")) + '</h3></div><p class="hint">Put cash from your wallet into your bank account.</p>' +
            amountField("dep") + quickChips("dep", [100, 500, 1000, 5000, 10000]) +
            '<button class="primary" data-act="dep-go">' + ic("down") + " Deposit cash</button></div>";
    }

    function viewWithdraw() {
        var bal = num(S.player.balance);
        return '<div class="panel narrow"><div class="ph"><h3>' + esc(tr("withdraw", "Withdraw")) + '</h3><span class="tag">Available ' + esc(money(bal)) + "</span></div><p class=\"hint\">Take cash out of your bank account.</p>" +
            amountField("wd") + quickChips("wd", [100, 250, 500, 1000, 2500, 5000], bal) +
            '<button class="primary" data-act="wd-go">' + ic("up") + " Withdraw cash</button></div>";
    }

    function viewTransfer() {
        var bal = num(S.player.balance);
        return '<div class="panel narrow"><div class="ph"><h3>' + esc(tr("transfer", "Transfer")) + '</h3><span class="tag">Available ' + esc(money(bal)) + "</span></div>" +
            '<p class="hint">Send money to another player by their server ID. They must be online.</p>' +
            '<label class="field"><span class="cur">#</span><input data-in="trto" inputmode="numeric" autocomplete="off" placeholder="' + esc(tr("enter_target", "Enter target player ID")) + '" value="' + esc(S.inp.trto || "") + '"></label>' +
            amountField("tramt") + quickChips("tramt", [100, 500, 1000, 5000], bal) +
            '<label class="field"><input data-in="trnote" maxlength="60" autocomplete="off" placeholder="Note (optional)" value="' + esc(S.inp.trnote || "") + '"></label>' +
            '<button class="primary" data-act="tr-go">' + ic("send") + " Send money</button></div>";
    }

    function histList() {
        var q = S.search.trim().toLowerCase();
        var list = S.tx.filter(function (t) {
            var s = signed(t), ty = String(t.type || "");
            if (S.filter === "in" && !(s > 0)) return false;
            if (S.filter === "out" && !(s < 0)) return false;
            if (S.filter === "week") { var dd = parseDate(t.date); if (!dd || dd.getTime() < Date.now() - 7 * 86400000) return false; }
            if (S.filter === "transfer" && ty.indexOf("transfer") < 0) return false;
            if (S.filter === "savings" && ty.indexOf("savings") < 0 && ty !== "account_transfer") return false;
            return !q || String(t.description || "").toLowerCase().indexOf(q) >= 0 || typeInfo(t.type).label.toLowerCase().indexOf(q) >= 0;
        });
        list.sort(function (a, b) {
            if (S.sort === "high") return Math.abs(Number(b.amount) || 0) - Math.abs(Number(a.amount) || 0);
            var da = (parseDate(a.date) || 0).valueOf(), db = (parseDate(b.date) || 0).valueOf();
            return S.sort === "old" ? da - db : db - da;
        });
        return list.length ? list.map(txRow).join("") : '<div class="empty">Nothing matches</div>';
    }

    function viewHistory() {
        var f = [["all", "All"], ["in", "Money in"], ["out", "Money out"], ["week", "This week"], ["transfer", "Transfers"]];
        if (S.player.allowSavingsAccounts) f.push(["savings", "Savings"]);
        return '<div class="panel"><div class="ph"><h3>' + esc(tr("transaction_history", "Transaction history")) + '</h3><button class="danger" data-act="clear-open">' + ic("trash") + " Clear history</button></div>" +
            '<div class="tools"><label class="field s"><input data-in="search" placeholder="Search transactions" value="' + esc(S.search) + '"></label>' +
            '<div class="chips">' + f.map(function (x) { return '<button class="chip' + (S.filter === x[0] ? " on" : "") + '" data-act="filter:' + x[0] + '">' + x[1] + "</button>"; }).join("") + "</div>" +
            '<select data-in="sort"><option value="new"' + (S.sort === "new" ? " selected" : "") + '>Newest first</option><option value="old"' + (S.sort === "old" ? " selected" : "") + '>Oldest first</option><option value="high"' + (S.sort === "high" ? " selected" : "") + ">Highest amount</option></select></div>" +
            '<div class="txlist tall" id="histList">' + histList() + "</div></div>";
    }

    function viewSavings() {
        var p = S.player;
        if (!p.allowSavingsAccounts) return viewOverview();
        if (!p.hasSavingsAccount) {
            return '<div class="panel narrow center">' + ic("coin", "big") + "<h3>" + esc(tr("savings_account", "Savings account")) + '</h3><p class="hint">Keep money apart from your everyday balance. Move funds in and out whenever you like.</p>' +
                '<button class="primary" data-act="sv-open">' + esc(tr("create_savings", "Create savings account")) + "</button></div>";
        }
        var toSav = S.sv === "to-savings", bal = toSav ? num(p.balance) : num(p.savingsBalance);
        return '<div class="grid2"><div class="col"><div class="panel bal"><span class="lbl">' + esc(tr("savings_account", "Savings account")) + '</span><div class="big">' + esc(money(p.savingsBalance)) +
            '</div><div class="stats"><div><span>Checking</span><b>' + esc(money(p.balance)) + "</b></div><div><span>Account</span><b>" + esc(p.savingsAccountNumber || "") + "</b></div></div></div>" +
            '<button class="danger wide" data-act="sv-close-open">Close savings account</button></div>' +
            '<div class="col"><div class="panel"><div class="ph"><h3>Move money</h3></div>' +
            '<div class="seg"><button class="' + (toSav ? "on" : "") + '" data-act="svdir:to-savings">Checking &rarr; Savings</button><button class="' + (toSav ? "" : "on") + '" data-act="svdir:to-checking">Savings &rarr; Checking</button></div>' +
            amountField("svamt") + quickChips("svamt", [100, 500, 1000, 5000], bal) +
            '<button class="primary" data-act="sv-go">' + ic("swap") + " Move money</button></div></div></div>";
    }

    function viewSecurity() {
        var has = S.player.hasPin;
        return '<div class="panel narrow center">' + ic("shield", "big") + "<h3>Card PIN</h3><p class=\"hint\">" +
            (has ? "Your PIN is set. You need it to use ATMs. Never share it with anyone." : "Set a 4 digit PIN. ATMs will not work until you have one.") + '</p>' +
            '<div class="status ' + (has ? "ok" : "no") + '">' + (has ? "PIN active" : "No PIN set") + "</div>" +
            '<button class="primary" data-act="pin-open">' + ic("lock") + (has ? " Change PIN" : " Set up PIN") + "</button></div>";
    }

    function viewATM() {
        var p = S.player, bal = num(p.balance);
        return '<div class="grid2"><div class="col">' + bankCard() + acctCards() +
            '<div class="panel"><div class="ph"><h3>Last transactions</h3>' + spark(S.tx) + '</div><div class="txlist">' + (S.tx.slice(0, 4).map(txRow).join("") || '<div class="empty">No transactions yet</div>') + "</div></div></div>" +
            '<div class="col"><div class="panel"><div class="ph"><h3>Quick cash</h3><span class="tag">Available ' + esc(money(bal)) + '</span></div>' +
            '<div class="cash">' + [100, 250, 500, 1000, 2500, 5000].map(function (a) { return '<button class="cashbtn" data-act="cash:' + a + '"' + (a > bal ? " disabled" : "") + ">" + money(a) + "</button>"; }).join("") + "</div></div>" +
            '<div class="panel"><div class="ph"><h3>Other amount</h3></div>' + amountField("atm") +
            '<div class="two"><button class="primary" data-act="atm-w">' + ic("up") + ' Withdraw</button><button class="primary alt" data-act="atm-d">' + ic("down") + " Deposit</button></div></div></div></div>";
    }

    // ---------- shell ----------
    var TABS = [["overview", "home", "Account"], ["deposit", "down", "Deposit"], ["withdraw", "up", "Withdraw"], ["transfer", "send", "Transfer"], ["history", "history", "History"], ["savings", "coin", "Savings"], ["security", "lock", "Security"]];

    function body() {
        if (S.atm) return viewATM();
        switch (S.tab) {
            case "deposit": return viewDeposit();
            case "withdraw": return viewWithdraw();
            case "transfer": return viewTransfer();
            case "history": return viewHistory();
            case "savings": return viewSavings();
            case "security": return viewSecurity();
            default: return viewOverview();
        }
    }

    function nav() {
        if (S.atm) return "";
        return '<nav class="nav">' + TABS.filter(function (t) { return t[0] !== "savings" || S.player.allowSavingsAccounts; }).map(function (t) {
            return '<button class="navb' + (S.tab === t[0] ? " on" : "") + '" data-act="tab:' + t[0] + '">' + ic(t[1]) + "<span>" + esc(t[2] === "Account" ? tr("account", "Account") : t[2]) + "</span></button>";
        }).join("") + '<div class="navfoot"><img src="assets/badge.png" alt=""><span>Secure banking by<br>Vice Beach Roleplay</span></div></nav>';
    }

    function modalHtml() {
        var m = S.modal;
        if (!m) return "";
        if (m === "clear") return dlg("Clear transaction history?", "This removes every transaction from your history. Your balance does not change. This cannot be undone.", "clear-confirm", "Clear history", true);
        if (m === "svclose") return dlg("Close savings account?", "Any money in your savings is moved back to your checking account.", "sv-close-confirm", "Close account", true);
        if (m === "pin") return pinSetupHtml();
        return "";
    }
    function dlg(title, text, act, label, danger) {
        return '<div class="modal"><div class="dlg"><h3>' + esc(title) + "</h3><p>" + esc(text) + '</p><div class="two"><button class="ghost" data-act="modal-close">Cancel</button><button class="' + (danger ? "danger solid" : "primary") + '" data-act="' + act + '">' + esc(label) + "</button></div></div></div>";
    }

    function dots(value) { var s = ""; for (var i = 0; i < 4; i++) s += '<i class="' + (i < value.length ? "f" : "") + '"></i>'; return '<div class="dots">' + s + "</div>"; }
    function keypad(prefix) {
        var k = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "del"];
        return '<div class="pad">' + k.map(function (x) {
            if (x === "") return "<span></span>";
            if (x === "del") return '<button data-act="' + prefix + '-del" aria-label="Delete">' + ic("back") + "</button>";
            return '<button data-act="' + prefix + "-d:" + x + '">' + x + "</button>";
        }).join("") + "</div>";
    }
    function pinSetupHtml() {
        var p = S.pin, confirming = p.step === "confirm";
        return '<div class="modal"><div class="dlg pin"><h3>' + (confirming ? "Confirm your PIN" : "Choose a 4 digit PIN") + "</h3><p>" + (confirming ? "Type the same PIN again." : "You will use it at ATMs.") + "</p>" +
            dots(p.cur) + '<div class="err">' + esc(p.err) + "</div>" + keypad("pin") +
            '<div class="two"><button class="ghost" data-act="modal-close">Cancel</button><button class="primary" data-act="pin-next"' + (p.cur.length === 4 ? "" : " disabled") + ">" + (confirming ? "Save PIN" : "Next") + "</button></div></div></div>";
    }
    function entryHtml() {
        var e = S.entry;
        return '<div class="shell small"><div class="dlg pin lg"><img class="pbadge" src="assets/badge.png" alt=""><h3>Enter your PIN</h3><p>Use the keypad or your keyboard.</p>' +
            dots(e.value) + '<div class="err" id="entryErr">' + esc(e.err) + "</div>" + keypad("pe") +
            '<div class="two"><button class="ghost" data-act="pe-cancel">Cancel</button><button class="primary" data-act="pe-ok"' + (e.value.length === 4 ? "" : " disabled") + ">Confirm</button></div></div></div>";
    }

    function render() {
        if (!S.visible && !S.entry.open) { root.hidden = true; root.innerHTML = ""; return; }
        root.hidden = false;
        if (!S.visible && S.entry.open) { root.innerHTML = '<div class="veil">' + entryHtml() + "</div>"; return; }
        root.innerHTML = '<div class="veil"><div class="shell' + (S.atm ? " atm" : "") + '">' +
            '<header class="top"><div class="brand"><img class="badge" src="assets/badge.png" alt=""><div class="bt"><span class="eyebrow">' + (S.atm ? "ATM" : "Online banking") + " &middot; Vice Beach Roleplay</span><h1>" + esc(S.bankName) + "</h1></div></div>" +
            '<img class="wordmark" src="assets/wordmark.png" alt="Vice Beach Roleplay"><div class="who"><span class="av">' + esc(String(S.player.name || "?").charAt(0).toUpperCase()) + '</span><span>' + esc(S.player.name || "Guest") + '</span></div>' +
            '<button class="ghost" data-act="close">' + esc(tr("close", "Close")) + " <kbd>Esc</kbd></button></header>" +
            '<div class="main">' + nav() + '<section class="content" id="content">' + body() + "</section></div>" +
            '<footer class="foot"><span>Vice Beach Roleplay &middot; Your money, your city</span><span>' + (S.atm ? "Take your card and cash when you are done" : "Never share your PIN") + "</span></footer>" +
            modalHtml() + "</div></div>";
    }

    function toast(text, kind) {
        var el = document.createElement("div");
        el.className = "toast " + (kind || "info");
        var i = document.createElement("span");
        i.className = "ti"; i.textContent = kind === "ok" ? "✓" : kind === "bad" ? "!" : "i";
        el.appendChild(i);
        el.appendChild(document.createTextNode(text));
        toasts.appendChild(el);
        setTimeout(function () { el.classList.add("out"); setTimeout(function () { el.remove(); }, 300); }, 3200);
    }

    // ---------- actions ----------
    function startPending(label) { S.pending = { before: num(S.player.balance), savBefore: num(S.player.savingsBalance), label: label, at: Date.now() }; setTimeout(function () { if (S.pending && Date.now() - S.pending.at >= 1900) { toast("Request sent. Check the notification for the result.", "info"); S.pending = null; } }, 2000); }
    function reset(id) { S.inp[id] = ""; }

    function needAmount(id, max) {
        var a = num(S.inp[id]);
        if (a <= 0) { toast("Enter an amount first", "bad"); return 0; }
        if (max != null && a > max) { toast("That is more than you have available", "bad"); return 0; }
        return a;
    }

    var ACT = {
        close: function () { post("closeBank"); S.visible = false; S.modal = null; render(); },
        "modal-close": function () { S.modal = null; S.pin = { step: "set", first: "", cur: "", err: "" }; render(); },
        "dep-go": function () { var a = needAmount("dep"); if (!a) return; startPending("dep"); post("deposit", { amount: a }); reset("dep"); },
        "wd-go": function () { var a = needAmount("wd", num(S.player.balance)); if (!a) return; startPending("wd"); post("withdraw", { amount: a }); reset("wd"); },
        "tr-go": function () {
            var to = String(S.inp.trto || "").trim(), a = needAmount("tramt", num(S.player.balance));
            if (!to) { toast("Enter the player ID to send to", "bad"); return; }
            if (!a) return;
            startPending("tr"); post("transfer", { recipient: to, amount: a, description: S.inp.trnote || "" });
            S.inp.tramt = ""; S.inp.trnote = ""; S.inp.trto = "";
        },
        "atm-w": function () { var a = needAmount("atm", num(S.player.balance)); if (!a) return; startPending("wd"); post("withdraw", { amount: a }); reset("atm"); },
        "atm-d": function () { var a = needAmount("atm"); if (!a) return; startPending("dep"); post("deposit", { amount: a }); reset("atm"); },
        "sv-open": function () { startPending("sv"); post("openSavingsAccount"); },
        "sv-go": function () {
            var toSav = S.sv === "to-savings", a = needAmount("svamt", toSav ? num(S.player.balance) : num(S.player.savingsBalance));
            if (!a) return; startPending("sv");
            post("transferBetweenAccounts", { fromAccount: toSav ? "checking" : "savings", toAccount: toSav ? "savings" : "checking", amount: a }); reset("svamt");
        },
        "sv-close-open": function () { S.modal = "svclose"; render(); },
        "sv-close-confirm": function () { post("closeSavingsAccount"); S.modal = null; S.tab = "overview"; render(); },
        "clear-open": function () { S.modal = "clear"; render(); },
        "clear-confirm": function () { post("clearAllTransactions"); S.tx = []; S.modal = null; render(); toast("History cleared", "ok"); },
        "pin-open": function () { S.modal = "pin"; S.pin = { step: "set", first: "", cur: "", err: "" }; render(); },
        "pin-del": function () { S.pin.cur = S.pin.cur.slice(0, -1); S.pin.err = ""; render(); },
        "pin-next": function () {
            var p = S.pin;
            if (p.cur.length !== 4) return;
            if (p.step === "set") { p.first = p.cur; p.cur = ""; p.step = "confirm"; p.err = ""; render(); return; }
            if (p.first === p.cur) { post("setupPin", { pin: p.cur }); S.player.hasPin = true; S.modal = null; S.pin = { step: "set", first: "", cur: "", err: "" }; render(); toast("PIN saved", "ok"); return; }
            S.pin = { step: "set", first: "", cur: "", err: "The PINs did not match, try again" }; render();
        },
        "pe-del": function () { S.entry.value = S.entry.value.slice(0, -1); S.entry.err = ""; render(); },
        "pe-ok": function () { if (S.entry.value.length === 4) { post("verifyPin", { pin: S.entry.value }); } },
        "pe-cancel": function () { S.entry = { open: false, value: "", err: "" }; post("closePinEntry"); render(); },
    };

    function handleAct(act) {
        var parts = act.split(":"), key = parts[0], arg = parts.slice(1).join(":");
        if (ACT[key]) return ACT[key]();
        if (key === "tab") { S.tab = arg; render(); }
        else if (key === "filter") { S.filter = arg; render(); }
        else if (key === "svdir") { S.sv = arg; S.inp.svamt = ""; render(); }
        else if (key === "cash") { var a = num(arg); if (a > num(S.player.balance)) return toast("Not enough money in your account", "bad"); startPending("wd"); post("withdraw", { amount: a }); }
        else if (key === "quick") { var q = arg.split(":"); S.inp[q[0]] = String(num(q[1])); var i = root.querySelector('[data-in="' + q[0] + '"]'); if (i) i.value = Number(S.inp[q[0]]).toLocaleString("en-US"); }
        else if (key === "pin-d") { if (S.pin.cur.length < 4) { S.pin.cur += arg; S.pin.err = ""; render(); } }
        else if (key === "pe-d") { if (S.entry.value.length < 4) { S.entry.value += arg; S.entry.err = ""; render(); } }
    }

    // ---------- events ----------
    root.addEventListener("click", function (e) {
        var b = e.target.closest("[data-act]");
        if (b && !b.disabled) handleAct(b.getAttribute("data-act"));
    });

    root.addEventListener("input", function (e) {
        var el = e.target, id = el.getAttribute("data-in");
        if (!id) return;
        if (["dep", "wd", "tramt", "svamt", "atm"].indexOf(id) >= 0) {
            var digits = el.value.replace(/[^\d]/g, "").slice(0, 9);
            S.inp[id] = digits;
            el.value = digits ? Number(digits).toLocaleString("en-US") : "";
        } else if (id === "trto") {
            S.inp.trto = el.value.replace(/[^\d]/g, "").slice(0, 6); el.value = S.inp.trto;
        } else if (id === "trnote") { S.inp.trnote = el.value; }
        else if (id === "search") { S.search = el.value; var l = document.getElementById("histList"); if (l) l.innerHTML = histList(); }
        else if (id === "sort") { S.sort = el.value; var l2 = document.getElementById("histList"); if (l2) l2.innerHTML = histList(); }
    });
    root.addEventListener("change", function (e) { if (e.target.getAttribute && e.target.getAttribute("data-in") === "sort") { S.sort = e.target.value; var l = document.getElementById("histList"); if (l) l.innerHTML = histList(); } });

    window.addEventListener("keydown", function (e) {
        if (!S.visible && !S.entry.open) return;
        var typing = e.target && /^(INPUT|SELECT|TEXTAREA)$/.test(e.target.tagName);
        if (S.entry.open && !S.visible) {
            if (/^\d$/.test(e.key)) { handleAct("pe-d:" + e.key); e.preventDefault(); }
            else if (e.key === "Backspace") { ACT["pe-del"](); e.preventDefault(); }
            else if (e.key === "Enter") { ACT["pe-ok"](); }
            else if (e.key === "Escape") { ACT["pe-cancel"](); }
            return;
        }
        if (S.modal === "pin" && !typing) {
            if (/^\d$/.test(e.key)) { handleAct("pin-d:" + e.key); e.preventDefault(); return; }
            if (e.key === "Backspace") { ACT["pin-del"](); e.preventDefault(); return; }
            if (e.key === "Enter") { ACT["pin-next"](); return; }
        }
        if (e.key === "Escape") { if (S.modal) { ACT["modal-close"](); } else { ACT.close(); } e.preventDefault(); }
        else if (e.key === "Enter" && typing && e.target.getAttribute("data-in")) {
            var map = { dep: "dep-go", wd: "wd-go", tramt: "tr-go", trto: "tr-go", trnote: "tr-go", svamt: "sv-go", atm: "atm-w" };
            var a = map[e.target.getAttribute("data-in")]; if (a) ACT[a]();
        }
    });

    // ---------- messages from the game ----------
    function applyData(d) {
        var before = S.pending;
        if (d.playerData) S.player = d.playerData;
        if (d.transactions) S.tx = d.transactions;
        if (d.balanceHistory) S.hist = d.balanceHistory;
        if (before) {
            var delta = num(S.player.balance) - before.before, sd = num(S.player.savingsBalance) - before.savBefore;
            if (delta !== 0 || sd !== 0) {
                toast(delta > 0 ? money(delta) + " added to your account" : delta < 0 ? money(-delta) + " left your account" : "Savings updated", delta >= 0 ? "ok" : "info");
                S.pending = null;
            }
        }
    }

    window.addEventListener("message", function (ev) {
        var d = ev.data || {};
        switch (d.type) {
            case "openBank":
                S.visible = true; S.atm = !!d.isATM; S.bankName = d.bankName || S.bankName; S.t = d.translations || S.t;
                S.player = d.playerData || S.player; S.tx = d.transactions || []; S.hist = d.balanceHistory || [];
                S.tab = "overview"; S.modal = null; S.filter = "all"; S.search = ""; S.sort = "new"; S.inp = {}; S.entry.open = false; S.pending = null;
                render(); break;
            case "closeBank": S.visible = false; S.modal = null; S.entry = { open: false, value: "", err: "" }; render(); break;
            case "updateBankingData": applyData(d); render(); break;
            case "updateTransactions": S.tx = d.transactions || []; render(); break;
            case "pinSetupSuccess": S.player.hasPin = true; render(); break;
            case "showPinEntry": S.visible = false; S.entry = { open: true, value: "", err: "" }; render(); break;
            case "pinVerificationSuccess": S.entry = { open: false, value: "", err: "" }; render(); break;
            case "pinVerificationFailed":
                S.entry.value = ""; S.entry.err = "Incorrect PIN. Try again."; render();
                var box = root.querySelector(".dlg"); if (box) { box.classList.add("shake"); }
                setTimeout(function () { S.entry.err = ""; var er = document.getElementById("entryErr"); if (er) er.textContent = ""; }, 3000); break;
            case "savingsAccountClosed":
                post("getPlayerData").then(function (r) { return r.json(); }).then(function (p) { if (p) { S.player = p; render(); } }).catch(function () { }); break;
        }
    });
})();
