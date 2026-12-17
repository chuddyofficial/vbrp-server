// VBRP progress bar. Same NUI messages as before: { action: 'progress', label, duration } and { action: 'cancel' };
// reports back to the client with the FinishAction callback when the bar fills.
(function () {
    "use strict";

    var box, labelEl, pctEl, barEl;
    var frame = null;
    var hideTimer = null;
    var finishTimer = null;

    function postAction(action) {
        fetch("https://progressbar/" + action, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({}),
        });
    }

    function stopFrame() {
        if (frame) {
            cancelAnimationFrame(frame);
            frame = null;
        }
    }

    function reset() {
        stopFrame();
        clearTimeout(hideTimer);
        clearTimeout(finishTimer);
    }

    function hide(delay) {
        box.classList.remove("show");
        box.classList.add("leaving");
        hideTimer = setTimeout(function () {
            box.style.display = "none";
            barEl.style.width = "0%";
            box.classList.remove("leaving", "cancelled");
        }, delay || 280);
    }

    function start(data) {
        reset();
        var duration = parseInt(data.duration, 10);
        if (!duration || duration < 1) duration = 1;

        box.classList.remove("leaving", "cancelled");
        box.classList.toggle("cancelable", data.canCancel === true);
        box.style.display = "block";
        labelEl.textContent = data.label || "Working";
        barEl.style.width = "0%";
        pctEl.textContent = "0%";
        // next frame so the fade-in transition runs from the hidden state
        requestAnimationFrame(function () { box.classList.add("show"); });

        var t0 = Date.now();
        function tick() {
            var done = Math.min(1, (Date.now() - t0) / duration);
            barEl.style.width = (done * 100).toFixed(1) + "%";
            pctEl.textContent = Math.round(done * 100) + "%";
            if (done < 1) {
                frame = requestAnimationFrame(tick);
            } else {
                frame = null;
                finishTimer = setTimeout(function () {
                    hide();
                    postAction("FinishAction");
                }, 100);
            }
        }
        frame = requestAnimationFrame(tick);
    }

    function cancel() {
        stopFrame();
        clearTimeout(finishTimer);
        box.classList.add("cancelled");
        labelEl.textContent = "Cancelled";
        hideTimer = setTimeout(function () { hide(); }, 700);
    }

    document.addEventListener("DOMContentLoaded", function () {
        box = document.getElementById("progress-container");
        labelEl = document.getElementById("progress-label");
        pctEl = document.getElementById("progress-percentage");
        barEl = document.getElementById("progress-bar");

        window.addEventListener("message", function (event) {
            var d = event.data || {};
            if (d.action === "progress") start(d);
            else if (d.action === "cancel") cancel();
        });
    });
})();
