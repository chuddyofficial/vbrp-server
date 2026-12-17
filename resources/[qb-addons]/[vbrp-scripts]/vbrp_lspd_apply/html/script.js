(function () {
    const DRAFT_KEY = 'vbrp_lspd_apply_draft_v2';
    const FIELDS = ['age', 'discord', 'availability', 'whyJoin', 'priorExperience', 'scenarioAnswer'];
    const FIELD_STEP = { age: 1, discord: 1, availability: 1, whyJoin: 2, priorExperience: 2, scenarioAnswer: 2, confirm: 3 };
    const REVIEW_LABELS = [
        ['age', 'Age'],
        ['discord', 'Discord'],
        ['availability', 'Availability and timezone'],
        ['whyJoin', 'Why do you want to join the LSPD?'],
        ['priorExperience', 'Prior experience'],
        ['scenarioAnswer', 'Scenario answer'],
    ];

    const $ = function (id) { return document.getElementById(id); };
    const appEl = $('app');
    const formWrap = $('formWrap');
    const statusPanel = $('statusPanel');
    const banner = $('banner');
    const nextBtn = $('nextBtn');
    const backBtn = $('backBtn');
    const submitBtn = $('submitBtn');

    let step = 1;
    let minAnswer = 40;
    let maxAnswer = 3000;
    let minAge = 18;
    let ageLocked = false;
    let submitted = false;

    function post(name, data) {
        return fetch('https://' + GetParentResourceName() + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(function () {});
    }

    // ---- draft (kept in this browser only; never sent anywhere until you submit) ----

    function saveDraft() {
        if (submitted) return;
        try {
            const draft = {};
            FIELDS.forEach(function (f) { if (f !== 'age') draft[f] = $(f).value; });
            localStorage.setItem(DRAFT_KEY, JSON.stringify(draft));
            $('draftNote').textContent = 'Draft saved';
        } catch (e) { /* storage can be unavailable; the form still works */ }
    }

    function loadDraft() {
        try {
            const raw = localStorage.getItem(DRAFT_KEY);
            if (!raw) return false;
            const draft = JSON.parse(raw);
            let any = false;
            FIELDS.forEach(function (f) {
                if (f !== 'age' && typeof draft[f] === 'string' && draft[f]) {
                    $(f).value = draft[f];
                    any = true;
                }
            });
            return any;
        } catch (e) { return false; }
    }

    function clearDraft() {
        try { localStorage.removeItem(DRAFT_KEY); } catch (e) { /* ignore */ }
    }

    // ---- helpers ----

    function setAge(dob) {
        const ageEl = $('age');
        const m = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$/.exec(dob);
        if (m) {
            const now = new Date();
            let age = now.getFullYear() - Number(m[1]);
            if (now.getMonth() + 1 < Number(m[2]) || (now.getMonth() + 1 === Number(m[2]) && now.getDate() < Number(m[3]))) age -= 1;
            ageEl.value = age;
            ageEl.readOnly = true;
            ageLocked = true;
            $('ageHint').textContent = 'Worked out from your character record.';
        } else {
            ageEl.value = '';
            ageEl.readOnly = false;
            ageLocked = false;
            $('ageHint').textContent = 'Enter your character\'s age.';
        }
    }

    function updateCounters() {
        ['whyJoin', 'scenarioAnswer'].forEach(function (id) {
            const len = $(id).value.trim().length;
            const el = $(id + 'Count');
            el.textContent = len < minAnswer ? len + ' of ' + minAnswer + ' characters minimum' : len + ' characters';
            el.classList.toggle('short', len < minAnswer);
        });
    }

    function fieldWrap(name) {
        return document.querySelector('[data-field="' + name + '"]');
    }

    function setError(name, message) {
        const wrap = fieldWrap(name);
        if (!wrap) return;
        wrap.classList.toggle('invalid', !!message);
        const err = wrap.querySelector('.err') || (wrap.nextElementSibling && wrap.nextElementSibling.classList.contains('err') ? wrap.nextElementSibling : null);
        if (err) err.textContent = message || '';
    }

    function clearErrors() {
        Object.keys(FIELD_STEP).forEach(function (f) { setError(f, ''); });
        banner.classList.add('hidden');
    }

    function showBanner(message) {
        banner.textContent = message;
        banner.className = 'banner error';
    }

    // Returns the first problem on a step as { field, message }, or null.
    function validate(forStep) {
        if (forStep === 1) {
            const age = Number($('age').value);
            if (!age || age < minAge) return { field: 'age', message: ageLocked ? 'You must be at least ' + minAge + ' to apply.' : 'Enter your age (at least ' + minAge + ').' };
            if (!$('availability').value.trim()) return { field: 'availability', message: 'Tell us when you are usually online.' };
        }
        if (forStep === 2) {
            if ($('whyJoin').value.trim().length < minAnswer) return { field: 'whyJoin', message: 'Please write at least ' + minAnswer + ' characters.' };
            if ($('scenarioAnswer').value.trim().length < minAnswer) return { field: 'scenarioAnswer', message: 'Please write at least ' + minAnswer + ' characters.' };
        }
        if (forStep === 3) {
            if (!$('confirm').checked) return { field: 'confirm', message: 'Please tick the box to continue.' };
        }
        return null;
    }

    function renderReview() {
        const list = $('review');
        list.textContent = '';
        REVIEW_LABELS.forEach(function (pair) {
            const value = $(pair[0]).value.trim();
            if (!value && pair[0] === 'priorExperience') return;
            const item = document.createElement('div');
            item.className = 'item';
            const dt = document.createElement('dt');
            dt.textContent = pair[1];
            const dd = document.createElement('dd');
            dd.textContent = value || 'Not provided';
            item.appendChild(dt);
            item.appendChild(dd);
            list.appendChild(item);
        });
    }

    function goTo(n) {
        step = n;
        document.querySelectorAll('.pane').forEach(function (p) {
            p.classList.toggle('hidden', Number(p.dataset.pane) !== n);
        });
        document.querySelectorAll('.step').forEach(function (s) {
            const i = Number(s.dataset.step);
            s.classList.toggle('active', i === n);
            s.classList.toggle('done', i < n);
        });
        backBtn.classList.toggle('hidden', n === 1);
        nextBtn.classList.toggle('hidden', n === 3);
        submitBtn.classList.toggle('hidden', n !== 3);
        if (n === 3) renderReview();
    }

    function showStatus(title, message, ok) {
        formWrap.classList.add('hidden');
        statusPanel.classList.remove('hidden');
        statusPanel.classList.toggle('ok', !!ok);
        $('statusTitle').textContent = title;
        $('statusMessage').textContent = message;
    }

    function resetForm() {
        $('applyForm').reset();
        clearErrors();
        submitBtn.disabled = false;
        submitBtn.textContent = 'Submit application';
        submitted = false;
        goTo(1);
    }

    function closeMenu() {
        appEl.classList.add('hidden');
        post('closeForm');
    }

    // ---- events from the game ----

    window.addEventListener('message', function (event) {
        const data = event.data || {};

        if (data.action === 'open') {
            minAnswer = data.minAnswer || 40;
            maxAnswer = data.maxAnswer || 3000;
            minAge = data.minAge || 18;

            resetForm();
            $('whyJoin').maxLength = maxAnswer;
            $('priorExperience').maxLength = maxAnswer;
            $('scenarioAnswer').maxLength = maxAnswer;

            $('fullName').value = data.fullName || '';
            $('dob').value = data.dob || '';
            $('discord').value = data.discord || '';
            setAge(data.dob || '');

            const restored = loadDraft();
            $('draftNote').textContent = restored ? 'Draft restored from your last visit' : '';
            updateCounters();

            const open = !data.state || data.state === 'open';
            formWrap.classList.toggle('hidden', !open);
            statusPanel.classList.toggle('hidden', open);
            statusPanel.classList.remove('ok');
            if (!open) {
                const titles = { member: 'Already a member', pending: 'Application under review', cooldown: 'Please wait before re-applying', error: 'Unavailable' };
                $('statusTitle').textContent = titles[data.state] || 'Application status';
                $('statusMessage').textContent = data.message || '';
            }
            appEl.classList.remove('hidden');
        } else if (data.action === 'close') {
            appEl.classList.add('hidden');
        } else if (data.action === 'result') {
            submitBtn.disabled = false;
            submitBtn.textContent = 'Submit application';
            if (data.success) {
                submitted = true;
                clearDraft();
                showStatus('Application submitted', data.message || 'Your application was submitted.', true);
            } else {
                if (data.field && FIELD_STEP[data.field]) {
                    goTo(FIELD_STEP[data.field]);
                    setError(data.field, data.message || '');
                }
                showBanner(data.message || 'Something went wrong. Please try again.');
            }
        }
    });

    // ---- user actions ----

    nextBtn.addEventListener('click', function () {
        clearErrors();
        const problem = validate(step);
        if (problem) {
            setError(problem.field, problem.message);
            showBanner(problem.message);
            return;
        }
        goTo(step + 1);
    });

    backBtn.addEventListener('click', function () {
        clearErrors();
        goTo(step - 1);
    });

    submitBtn.addEventListener('click', function () {
        clearErrors();
        for (let s = 1; s <= 3; s++) {
            const problem = validate(s);
            if (problem) {
                goTo(s);
                setError(problem.field, problem.message);
                showBanner(problem.message);
                return;
            }
        }
        submitBtn.disabled = true;
        submitBtn.textContent = 'Submitting...';
        post('submitApplication', {
            age: $('age').value,
            discord: $('discord').value,
            availability: $('availability').value,
            whyJoin: $('whyJoin').value,
            priorExperience: $('priorExperience').value,
            scenarioAnswer: $('scenarioAnswer').value,
            confirm: $('confirm').checked === true,
        });
    });

    document.querySelectorAll('#availChips .chip').forEach(function (chip) {
        chip.addEventListener('click', function () {
            const input = $('availability');
            const add = chip.dataset.add;
            if (input.value.toLowerCase().indexOf(add.toLowerCase()) !== -1) return;
            input.value = input.value.trim() ? input.value.trim().replace(/[,;]+$/, '') + ', ' + add : add;
            saveDraft();
        });
    });

    FIELDS.forEach(function (f) {
        $(f).addEventListener('input', function () {
            updateCounters();
            saveDraft();
            const wrap = fieldWrap(f);
            if (wrap && wrap.classList.contains('invalid')) setError(f, '');
        });
    });

    $('confirm').addEventListener('change', function () { setError('confirm', ''); });

    $('closeBtn').addEventListener('click', closeMenu);
    $('statusCloseBtn').addEventListener('click', closeMenu);

    document.addEventListener('keyup', function (event) {
        if (event.key === 'Escape') closeMenu();
    });
})();
