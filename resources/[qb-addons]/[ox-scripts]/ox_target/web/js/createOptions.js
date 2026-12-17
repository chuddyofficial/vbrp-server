import { fetchNui } from "./fetchNui.js";
import { playHover, playSelect } from "./audio.js";

const optionsWrapper = document.getElementById("options-wrapper");
let optionIndex = 0;

// Called by main.js before (re)building the list so stagger delays restart.
export function resetOptions() {
  optionsWrapper.innerHTML = "";
  optionIndex = 0;
}

function onClick() {
  // When nuifocus is disabled after a click the hover event is never released,
  // so briefly kill pointer events on the clicked card.
  this.style.pointerEvents = "none";

  // Send the selection first so nothing (e.g. an audio hiccup) can block it.
  fetchNui("select", [this.targetType, this.targetId, this.zoneId]);
  playSelect();
  setTimeout(() => (this.style.pointerEvents = "auto"), 100);
}

export function createOptions(type, data, id, zoneId) {
  if (data.hide) return;

  const i = optionIndex++;

  const option = document.createElement("div");
  option.className = "option-container";
  option.style.setProperty("--i", i);
  option.targetType = type;
  option.targetId = id;
  option.zoneId = zoneId;

  // Icon chip — accent by default, per-option iconColor wins.
  const icon = document.createElement("i");
  icon.className = `fa-fw ${data.icon || "fa-solid fa-circle"} option-icon`;
  if (data.iconColor) icon.style.color = data.iconColor;

  const chip = document.createElement("span");
  chip.className = "option-chip";
  chip.appendChild(icon);

  const label = document.createElement("p");
  label.className = "option-label";
  label.textContent = data.label ?? "";

  const chevron = document.createElement("i");
  chevron.className = "fa-solid fa-chevron-right option-chevron";

  option.append(chip, label, chevron);

  option.addEventListener("mouseenter", playHover);
  option.addEventListener("click", onClick);

  optionsWrapper.appendChild(option);
}
