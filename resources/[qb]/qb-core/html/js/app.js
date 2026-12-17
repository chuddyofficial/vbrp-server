// VBRP notification NUI. Message API unchanged: { action: 'notify', text, type, length, caption }.
let NOTIFY_CONFIG = null;
const MAX_VISIBLE = 5;

const defaultConfig = {
    NotificationStyling: { group: false, position: "right", progress: true },
    VariantDefinitions: {
        success: { classes: "success", icon: "check_circle" },
        primary: { classes: "primary", icon: "notifications" },
        warning: { classes: "warning", icon: "warning" },
        error: { classes: "error", icon: "error" },
        police: { classes: "police", icon: "local_police" },
        ambulance: { classes: "ambulance", icon: "fas fa-ambulance" },
    },
};

// Inline SVG icons (no external fonts)
const ICONS = {
    success: "M12 2a10 10 0 100 20 10 10 0 000-20zm-1.2 14.3L6.5 12l1.4-1.4 2.9 2.9 5.3-5.3 1.4 1.4-6.7 6.7z",
    primary: "M12 22a2.4 2.4 0 002.4-2.4h-4.8A2.4 2.4 0 0012 22zm7-6.4V11c0-3.1-1.6-5.6-4.5-6.3V4a2.5 2.5 0 00-5 0v.7C6.6 5.4 5 7.9 5 11v4.6l-2 2V19h18v-1.4l-2-2z",
    warning: "M12 3L1.5 21h21L12 3zm1 14h-2v-2h2v2zm0-4h-2V9h2v4z",
    error: "M12 2a10 10 0 100 20 10 10 0 000-20zm1 15h-2v-2h2v2zm0-4h-2V7h2v6z",
    police: "M12 1L3 5v6c0 5.5 3.8 10.7 9 12 5.2-1.3 9-6.5 9-12V5l-9-4zm0 6l1.6 3.3 3.6.5-2.6 2.6.6 3.6L12 15.3l-3.2 1.7.6-3.6-2.6-2.6 3.6-.5L12 7z",
    ambulance: "M10 3h4v4h4v4h-4v4h-4v-4H6V7h4V3zM4 18h16v2H4v-2z",
    fire: "M13.5 0.7s.9 3.2-1.2 5.9C10.3 9.1 7 10.3 7 14.5A5 5 0 0017 14.5c0-1.7-.7-3-1.5-4.1.1 1.4-.4 2.3-1.3 2.8.6-3.4-.6-8.5-.7-12.5zM12 22a3 3 0 01-3-3c0-1.6 1.5-2.5 3-4.4 1.5 1.9 3 2.8 3 4.4a3 3 0 01-3 3z",
};
const TITLES = { success: "Success", primary: "Info", warning: "Warning", error: "Error", police: "Police", ambulance: "Medical" };

const fetchNui = async (evName, data) => {
    const resourceName = window.GetParentResourceName();
    const resp = await fetch(`https://${resourceName}/${evName}`, {
        body: JSON.stringify(data),
        headers: { "Content-Type": "application/json; charset=UTF8" },
        method: "POST",
    });
    return resp.json();
};

const determineStyleFromVariant = (variant) =>
    NOTIFY_CONFIG.VariantDefinitions[variant] ?? NOTIFY_CONFIG.VariantDefinitions["primary"] ?? defaultConfig.VariantDefinitions.primary;

const fetchNotifyConfig = async () => {
    try {
        NOTIFY_CONFIG = await fetchNui("getNotifyConfig", {});
        if (!NOTIFY_CONFIG || !NOTIFY_CONFIG.NotificationStyling) NOTIFY_CONFIG = defaultConfig;
    } catch (error) {
        NOTIFY_CONFIG = defaultConfig;
    }
};

const POSITION_MAP = {
    "top-left": { top: "1.6rem", left: "1.6rem" },
    "top-right": { top: "1.6rem", right: "1.6rem" },
    top: { top: "1.6rem", left: "50%", transform: "translateX(-50%)" },
    "bottom-left": { bottom: "1.6rem", left: "1.6rem" },
    "bottom-right": { bottom: "1.6rem", right: "1.6rem" },
    bottom: { bottom: "1.6rem", left: "50%", transform: "translateX(-50%)" },
    left: { top: "50%", left: "1.6rem", transform: "translateY(-50%)" },
    right: { top: "50%", right: "1.6rem", transform: "translateY(-50%)" },
    center: { top: "50%", left: "50%", transform: "translate(-50%, -50%)" },
};

let container = null;
let slideClass = "";

const getContainer = () => {
    if (container) return container;
    const pos = NOTIFY_CONFIG.NotificationStyling.position ?? "right";
    const isBottom = pos.startsWith("bottom");
    container = document.createElement("div");
    container.id = "notify-container";
    Object.assign(container.style, {
        flexDirection: isBottom ? "column-reverse" : "column",
        ...(POSITION_MAP[pos] ?? POSITION_MAP["right"]),
    });
    if (pos === "top") slideClass = "from-top";
    else if (pos === "bottom") slideClass = "from-bottom";
    else if (pos.endsWith("left")) slideClass = "from-left";
    document.body.appendChild(container);
    return container;
};

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const svgIcon = (path) => {
    const NS = "http://www.w3.org/2000/svg";
    const svg = document.createElementNS(NS, "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    const p = document.createElementNS(NS, "path");
    p.setAttribute("d", path);
    svg.appendChild(p);
    return svg;
};

const pickIcon = (style) => {
    const raw = String(style.icon || "");
    if (raw.indexOf("fire") !== -1) return ICONS.fire;
    if (raw.indexOf("ambulance") !== -1) return ICONS.ambulance;
    return ICONS[style.classes] || ICONS.primary;
};

// Text is inserted as plain text; <br> is kept as a line break, all other markup is dropped.
const setText = (el, value) => {
    const str = value === undefined || value === null ? "" : String(value);
    el.textContent = str.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "");
};

const removeItem = (item) => {
    if (!item || !item.parentNode || item._leaving) return;
    item._leaving = true;
    clearTimeout(item._timer);
    item.classList.remove("notify-show");
    item.classList.add("notify-hide");
    setTimeout(() => item.remove(), 350);
};

const showNotif = async ({ data }) => {
    if (data?.action !== "notify") return;
    if (!NOTIFY_CONFIG) await fetchNotifyConfig();

    const { text: message, type, length, caption } = data;
    const duration = length === undefined || length === null ? 5000 : Number(length);
    const style = determineStyleFromVariant(type ?? "primary");
    const showProgress = NOTIFY_CONFIG.NotificationStyling.progress && duration > 0;
    const c = getContainer();

    // optional grouping of identical notifications
    if (NOTIFY_CONFIG.NotificationStyling.group) {
        const key = `${type}|${message}|${caption}`;
        const same = Array.from(c.children).find((n) => n._key === key && !n._leaving);
        if (same) {
            same._count = (same._count || 1) + 1;
            let badge = same.querySelector(".notify-count");
            if (!badge) {
                badge = document.createElement("div");
                badge.className = "notify-count";
                same.insertBefore(badge, same.querySelector(".notify-progress"));
            }
            badge.textContent = "x" + same._count;
            return;
        }
    }

    const item = document.createElement("div");
    item.className = `notify-item ${style.classes} ${slideClass}`.trim();
    item._key = `${type}|${message}|${caption}`;

    const accent = document.createElement("div");
    accent.className = "notify-accent";
    const icon = document.createElement("div");
    icon.className = "notify-icon";
    icon.appendChild(svgIcon(pickIcon(style)));

    const content = document.createElement("div");
    content.className = "notify-content";
    const title = document.createElement("div");
    title.className = "notify-title";
    title.textContent = TITLES[style.classes] || "Info";
    const msg = document.createElement("div");
    msg.className = "notify-message";
    setText(msg, message);
    content.appendChild(title);
    content.appendChild(msg);
    if (caption) {
        const cap = document.createElement("div");
        cap.className = "notify-caption";
        setText(cap, caption);
        content.appendChild(cap);
    }

    item.appendChild(accent);
    item.appendChild(icon);
    item.appendChild(content);
    if (showProgress) {
        const bar = document.createElement("div");
        bar.className = "notify-progress";
        bar.style.animationDuration = duration + "ms";
        item.appendChild(bar);
    }

    c.appendChild(item);

    // max visible: drop the oldest ones
    const live = Array.from(c.children).filter((n) => !n._leaving);
    for (let i = 0; i < live.length - MAX_VISIBLE; i++) removeItem(live[i]);

    await sleep(20);
    item.classList.add("notify-show");

    if (duration > 0) item._timer = setTimeout(() => removeItem(item), duration);
};

window.addEventListener("message", showNotif);
window.addEventListener("load", fetchNotifyConfig);
