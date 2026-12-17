// VBRP key prompt. Messages unchanged: DRAW_TEXT / CHANGE_TEXT / HIDE_TEXT / KEY_PRESSED.
let direction = null;
let hideTimer = null;

const POSITIONS = ["left", "right", "top", "bottom"];

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const removeClass = (el, name) => el.classList.remove(name);
const addClass = (el, name) => el.classList.add(name);

// "[E] Open door" -> key-cap chip "E" + label. Plain text only (markup is stripped, <br> kept as newline).
const renderText = (el, raw) => {
    const str = (raw === undefined || raw === null ? "" : String(raw)).replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "");
    el.textContent = "";
    const re = /\[([^\]\n]{1,10})\]/g;
    let last = 0;
    let hasKey = false;
    let m;
    const pushLabel = (s) => {
        s = s.replace(/^\s*[-:|]\s*/, "").trim();
        if (!s) return;
        const span = document.createElement("span");
        span.className = "label";
        span.textContent = s;
        el.appendChild(span);
    };
    while ((m = re.exec(str)) !== null) {
        pushLabel(str.slice(last, m.index));
        const key = document.createElement("span");
        key.className = "keycap";
        key.textContent = m[1];
        el.appendChild(key);
        hasKey = true;
        last = m.index + m[0].length;
    }
    pushLabel(str.slice(last));
    if (hasKey) removeClass(el, "plain");
    else addClass(el, "plain");
};

const applyPosition = (el, position) => {
    POSITIONS.forEach((p) => removeClass(el, p));
    direction = POSITIONS.indexOf(position) !== -1 && position !== "bottom" ? position : "left";
    addClass(el, direction);
};

const drawText = async (textData) => {
    const text = document.getElementById("text");
    clearTimeout(hideTimer);
    removeClass(text, "hide");
    removeClass(text, "pressed");
    applyPosition(text, textData.position);
    renderText(text, textData.text);
    document.getElementById("drawtext-container").style.display = "block";
    await sleep(60);
    addClass(text, "show");
};

const changeText = async (textData) => {
    const text = document.getElementById("text");
    clearTimeout(hideTimer);
    removeClass(text, "show");
    addClass(text, "hide");
    await sleep(350);
    removeClass(text, "hide");
    removeClass(text, "pressed");
    applyPosition(text, textData.position);
    renderText(text, textData.text);
    document.getElementById("drawtext-container").style.display = "block";
    await sleep(60);
    addClass(text, "show");
};

const hideText = async () => {
    const text = document.getElementById("text");
    removeClass(text, "show");
    addClass(text, "hide");
    clearTimeout(hideTimer);
    hideTimer = setTimeout(() => {
        POSITIONS.forEach((p) => removeClass(text, p));
        removeClass(text, "hide");
        removeClass(text, "pressed");
        document.getElementById("drawtext-container").style.display = "none";
    }, 450);
};

const keyPressed = () => {
    addClass(document.getElementById("text"), "pressed");
};

window.addEventListener("message", (event) => {
    const data = event.data || {};
    const textData = data.data;
    switch (data.action) {
        case "DRAW_TEXT":
            return drawText(textData);
        case "CHANGE_TEXT":
            return changeText(textData);
        case "HIDE_TEXT":
            return hideText();
        case "KEY_PRESSED":
            return keyPressed();
        default:
            return;
    }
});
