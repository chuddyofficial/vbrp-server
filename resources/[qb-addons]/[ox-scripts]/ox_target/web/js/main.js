import { createOptions, resetOptions } from "./createOptions.js";
import { fetchNui } from "./fetchNui.js";
import { setSoundConfig } from "./audio.js";
import { applyConfig, renderEye } from "./theme.js";
import { openStudio } from "./studio.js";

const targetLayer = document.getElementById("target-layer");
const eye = document.getElementById("eye");

// ── Message handling ─────────────────────────────────────────────────────────
window.addEventListener("message", (event) => {
  const data = event.data;

  switch (data.event) {
    case "setConfig": {
      applyConfig(data.config);
      if (data.config && data.config.sound) setSoundConfig(data.config.sound);
      return;
    }

    case "visible": {
      resetOptions();
      targetLayer.classList.toggle("hidden", !data.state);
      return eye.classList.remove("eye-hover");
    }

    case "leftTarget": {
      resetOptions();
      return eye.classList.remove("eye-hover");
    }

    case "setTarget": {
      resetOptions();
      // Re-adding the class replays the acquire (blink) animation.
      eye.classList.remove("eye-hover");
      void eye.offsetWidth;
      eye.classList.add("eye-hover");

      if (data.options) {
        for (const type in data.options) {
          data.options[type].forEach((d, id) => createOptions(type, d, id + 1));
        }
      }

      if (data.zones) {
        for (let i = 0; i < data.zones.length; i++) {
          data.zones[i].forEach((d, id) => createOptions("zones", d, id + 1, i + 1));
        }
      }
      return;
    }

    case "openStudio":
      return openStudio(data);
  }
});

// First paint + ask the client for the live (admin-customised) config.
renderEye(eye.dataset.style || "eye");
fetchNui("uiReady", {}).catch(() => {});
