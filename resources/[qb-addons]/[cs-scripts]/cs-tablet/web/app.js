const isBrowser = !window.invokeNative;
const resourceName = isBrowser ? "cs-tablet" : GetParentResourceName();

const app = document.getElementById("app");
const moduleNav = document.getElementById("moduleNav");
const content = document.getElementById("content");
const toastEl = document.getElementById("toast");

let availableModules = [];
let activeModule = null;
let latest = {}; // last payload received per data topic

function post(endpoint, args) {
  return fetch(`https://${resourceName}/${endpoint}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify({ args: args || [] }),
  }).catch(() => {});
}

function toast(message) {
  toastEl.textContent = message;
  toastEl.classList.remove("hidden");
  clearTimeout(toast._t);
  toast._t = setTimeout(() => toastEl.classList.add("hidden"), 2500);
}

function el(html) {
  const div = document.createElement("div");
  div.innerHTML = html.trim();
  return div.firstElementChild;
}

function escapeHtml(str) {
  const d = document.createElement("div");
  d.textContent = str ?? "";
  return d.innerHTML;
}

// ═══════════════════════════════════════════
//  MODULE DEFINITIONS
// ═══════════════════════════════════════════

const MODULES = {
  profile: {
    onOpen: () => post("getProfile"),
    render: (data) => {
      if (!data) return `<div class="empty">Loading...</div>`;
      return `
        <h2 class="panel-title">Profile</h2>
        <div class="stat-grid">
          <div class="stat-tile"><div class="stat-label">Name</div><div class="stat-value" style="font-size:16px">${escapeHtml(data.name)}</div></div>
          <div class="stat-tile"><div class="stat-label">Identifier</div><div class="stat-value" style="font-size:14px">${escapeHtml(data.identifier)}</div></div>
          <div class="stat-tile"><div class="stat-label">Job</div><div class="stat-value" style="font-size:16px">${escapeHtml(data.job.label)}</div></div>
          <div class="stat-tile"><div class="stat-label">Grade</div><div class="stat-value" style="font-size:16px">${escapeHtml(data.job.gradeLabel)}</div></div>
        </div>
      `;
    },
  },

  banking: {
    onOpen: () => post("getBanking"),
    render: (data) => {
      if (!data) return `<div class="empty">Loading...</div>`;
      return `
        <h2 class="panel-title">Banking</h2>
        <div class="stat-grid">
          <div class="stat-tile"><div class="stat-label">Cash</div><div class="stat-value">$${Math.floor(data.cash).toLocaleString()}</div></div>
          <div class="stat-tile"><div class="stat-label">Bank</div><div class="stat-value">$${Math.floor(data.bank).toLocaleString()}</div></div>
        </div>
        <div class="row">
          <input type="number" id="transferId" placeholder="Server ID" />
          <input type="number" id="transferAmount" placeholder="Amount" />
          <button class="action" id="transferBtn">Send</button>
        </div>
      `;
    },
    afterRender: () => {
      document.getElementById("transferBtn").onclick = () => {
        const id = document.getElementById("transferId").value;
        const amount = document.getElementById("transferAmount").value;
        if (!id || !amount) return;
        post("transfer", [id, amount]).then(() => post("getBanking"));
        toast("Transfer sent");
      };
    },
  },

  businesses: {
    onOpen: () => post("getBusinesses"),
    render: (data) => {
      if (!data) return `<div class="empty">Loading...</div>`;
      if (!data.available) return `<div class="empty">No business data available for your job.</div>`;
      return `
        <h2 class="panel-title">Business</h2>
        <div class="stat-grid">
          <div class="stat-tile"><div class="stat-label">Job</div><div class="stat-value" style="font-size:16px">${escapeHtml(data.job)}</div></div>
          <div class="stat-tile"><div class="stat-label">Balance</div><div class="stat-value">$${Math.floor(data.balance).toLocaleString()}</div></div>
        </div>
        <div class="empty">Full hiring/finance tools are in the Business Manager boss menu.</div>
      `;
    },
  },

  citizens: {
    onOpen: () => {},
    render: () => `
      <h2 class="panel-title">Citizen Lookup</h2>
      <div class="row">
        <input type="text" id="citizenQuery" placeholder="Search name..." />
        <button class="action" id="citizenSearchBtn">Search</button>
      </div>
      <div id="citizenResultsList"></div>
    `,
    afterRender: () => {
      const run = () => {
        const q = document.getElementById("citizenQuery").value;
        post("searchCitizens", [q]);
      };
      document.getElementById("citizenSearchBtn").onclick = run;
      document.getElementById("citizenQuery").addEventListener("keydown", (e) => {
        if (e.key === "Enter") run();
      });
    },
    onData: (data) => {
      const listEl = document.getElementById("citizenResultsList");
      if (!listEl) return;
      const results = data?.results || [];
      const warrants = data?.warrants || {};
      if (!results.length) {
        listEl.innerHTML = `<div class="empty">No results.</div>`;
        return;
      }
      listEl.innerHTML = results.map((r) => {
        const w = warrants[r.identifier] || [];
        return `
          <div class="card">
            <div class="card-title">${escapeHtml(r.name)} ${w.length ? `<span class="badge">${w.length} WARRANT${w.length > 1 ? "S" : ""}</span>` : ""}</div>
            <div class="card-meta">ID: ${escapeHtml(r.identifier)} • DOB: ${escapeHtml(r.dob || "N/A")} • Phone: ${escapeHtml(r.phone || "N/A")}</div>
          </div>
        `;
      }).join("");
    },
  },

  vehicles: {
    onOpen: () => {},
    render: () => `
      <h2 class="panel-title">Vehicle Lookup</h2>
      <div class="row">
        <input type="text" id="plateQuery" placeholder="Plate..." />
        <button class="action" id="plateSearchBtn">Search</button>
      </div>
      <div id="vehicleResultsList"></div>
    `,
    afterRender: () => {
      const run = () => {
        const q = document.getElementById("plateQuery").value;
        post("searchVehicles", [q]);
      };
      document.getElementById("plateSearchBtn").onclick = run;
      document.getElementById("plateQuery").addEventListener("keydown", (e) => {
        if (e.key === "Enter") run();
      });
    },
    onData: (data) => {
      const listEl = document.getElementById("vehicleResultsList");
      if (!listEl) return;
      const results = data || [];
      if (!results.length) {
        listEl.innerHTML = `<div class="empty">No results.</div>`;
        return;
      }
      listEl.innerHTML = results.map((r) => `
        <div class="card">
          <div class="card-title">${escapeHtml(r.plate)}</div>
          <div class="card-meta">Owner: ${escapeHtml(r.owner || "Unknown")}</div>
        </div>
      `).join("");
    },
  },

  warrants: {
    onOpen: () => post("getWarrants"),
    render: (data) => {
      const list = data || [];
      return `
        <h2 class="panel-title">Warrants</h2>
        <div class="row">
          <input type="text" id="warrantIdentifier" placeholder="Citizen ID" />
          <input type="text" id="warrantName" placeholder="Name" />
          <input type="text" id="warrantReason" placeholder="Reason" />
          <button class="action" id="warrantCreateBtn">Issue</button>
        </div>
        <div id="warrantList">
          ${list.length ? list.map((w) => `
            <div class="card">
              <div class="card-title">${escapeHtml(w.target_name)}</div>
              <div class="card-meta">Reason: ${escapeHtml(w.reason)} • Issued by ${escapeHtml(w.issued_by_name)}</div>
              <button class="action danger" data-clear="${w.id}">Clear</button>
            </div>
          `).join("") : `<div class="empty">No active warrants.</div>`}
        </div>
      `;
    },
    afterRender: () => {
      document.getElementById("warrantCreateBtn").onclick = () => {
        const identifier = document.getElementById("warrantIdentifier").value;
        const name = document.getElementById("warrantName").value;
        const reason = document.getElementById("warrantReason").value;
        if (!identifier || !name || !reason) return;
        post("createWarrant", [identifier, name, reason]);
        toast("Warrant issued");
      };
      document.querySelectorAll("[data-clear]").forEach((btn) => {
        btn.onclick = () => post("clearWarrant", [btn.dataset.clear]);
      });
    },
  },

  reports: {
    onOpen: () => post("getReports"),
    render: (data) => {
      const list = data || [];
      return `
        <h2 class="panel-title">Reports</h2>
        <div class="row" style="flex-direction:column;align-items:stretch;">
          <input type="text" id="reportTitle" placeholder="Title" style="margin-bottom:8px" />
          <textarea id="reportContent" placeholder="Details..."></textarea>
          <button class="action" id="reportCreateBtn" style="margin-top:8px;align-self:flex-start;">File Report</button>
        </div>
        <div id="reportList">
          ${list.length ? list.map((r) => `
            <div class="card">
              <div class="card-title">${escapeHtml(r.title)} <span class="card-meta">#${escapeHtml(r.case_number)}</span></div>
              <div class="card-meta">By ${escapeHtml(r.author_name)} • ${escapeHtml(r.status)}</div>
              <div class="card-body">${escapeHtml(r.content)}</div>
            </div>
          `).join("") : `<div class="empty">No reports filed.</div>`}
        </div>
      `;
    },
    afterRender: () => {
      document.getElementById("reportCreateBtn").onclick = () => {
        const title = document.getElementById("reportTitle").value;
        const contentText = document.getElementById("reportContent").value;
        if (!title || !contentText) return;
        post("createReport", [title, contentText]);
        toast("Report filed");
      };
    },
  },

  notes: {
    onOpen: () => post("getNotes"),
    render: (data) => {
      const list = data || [];
      return `
        <h2 class="panel-title">Notes</h2>
        <div class="row" style="flex-direction:column;align-items:stretch;">
          <input type="text" id="noteTitle" placeholder="Title" style="margin-bottom:8px" />
          <textarea id="noteContent" placeholder="Note..."></textarea>
          <button class="action" id="noteCreateBtn" style="margin-top:8px;align-self:flex-start;">Save Note</button>
        </div>
        <div id="noteList">
          ${list.length ? list.map((n) => `
            <div class="card">
              <div class="card-title">${escapeHtml(n.title)}</div>
              <div class="card-body">${escapeHtml(n.content)}</div>
              <button class="action danger" data-delete="${n.id}" style="margin-top:8px;">Delete</button>
            </div>
          `).join("") : `<div class="empty">No notes yet.</div>`}
        </div>
      `;
    },
    afterRender: () => {
      document.getElementById("noteCreateBtn").onclick = () => {
        const title = document.getElementById("noteTitle").value;
        const contentText = document.getElementById("noteContent").value;
        if (!title || !contentText) return;
        post("addNote", [title, contentText]);
      };
      document.querySelectorAll("[data-delete]").forEach((btn) => {
        btn.onclick = () => post("deleteNote", [btn.dataset.delete]);
      });
    },
  },

  announcements: {
    onOpen: () => post("getAnnouncements"),
    render: (data) => {
      const list = data || [];
      return `
        <h2 class="panel-title">Announcements</h2>
        <div class="row" style="flex-direction:column;align-items:stretch;">
          <input type="text" id="annTitle" placeholder="Title" style="margin-bottom:8px" />
          <textarea id="annContent" placeholder="Message..."></textarea>
          <button class="action" id="annCreateBtn" style="margin-top:8px;align-self:flex-start;">Post</button>
        </div>
        <div id="annList">
          ${list.length ? list.map((a) => `
            <div class="card">
              <div class="card-title">${escapeHtml(a.title)}</div>
              <div class="card-meta">By ${escapeHtml(a.author_name)}</div>
              <div class="card-body">${escapeHtml(a.content)}</div>
            </div>
          `).join("") : `<div class="empty">No announcements.</div>`}
        </div>
      `;
    },
    afterRender: () => {
      document.getElementById("annCreateBtn").onclick = () => {
        const title = document.getElementById("annTitle").value;
        const contentText = document.getElementById("annContent").value;
        if (!title || !contentText) return;
        post("postAnnouncement", [title, contentText]);
      };
    },
  },

  dispatch: {
    onOpen: () => {},
    render: () => `
      <h2 class="panel-title">Dispatch</h2>
      <div class="row" style="flex-direction:column;align-items:stretch;">
        <input type="text" id="dispatchType" placeholder="Alert type (e.g. 10-80)" style="margin-bottom:8px" />
        <textarea id="dispatchMessage" placeholder="Message..."></textarea>
        <button class="action" id="dispatchSendBtn" style="margin-top:8px;align-self:flex-start;">Send Alert</button>
      </div>
      <div class="empty">Alerts go to all on-duty units for configured jobs.</div>
    `,
    afterRender: () => {
      document.getElementById("dispatchSendBtn").onclick = () => {
        const type = document.getElementById("dispatchType").value;
        const message = document.getElementById("dispatchMessage").value;
        if (!type || !message) return;
        post("sendDispatch", [type, message, null]);
        toast("Dispatch sent");
      };
    },
  },
};

// ═══════════════════════════════════════════
//  NAV / RENDER
// ═══════════════════════════════════════════

function buildNav() {
  moduleNav.innerHTML = "";
  for (const mod of availableModules) {
    const btn = el(`<button class="module-btn" data-key="${mod.key}">${escapeHtml(mod.label)}</button>`);
    btn.onclick = () => selectModule(mod.key);
    moduleNav.appendChild(btn);
  }
}

function selectModule(key) {
  activeModule = key;
  document.querySelectorAll(".module-btn").forEach((b) => b.classList.toggle("active", b.dataset.key === key));

  const mod = MODULES[key];
  if (!mod) {
    content.innerHTML = `<div class="empty">Module not implemented.</div>`;
    return;
  }

  content.innerHTML = mod.render(latest[key]);
  if (mod.afterRender) mod.afterRender();
  if (mod.onOpen) mod.onOpen();
}

function open(modules) {
  availableModules = modules || [];
  buildNav();
  app.classList.remove("hidden");
  if (availableModules.length) selectModule(availableModules[0].key);
}

function close() {
  app.classList.add("hidden");
  activeModule = null;
  post("close");
}

window.addEventListener("message", (event) => {
  const { action, data, modules } = event.data;

  if (action === "open") {
    open(modules);
    return;
  }
  if (action === "close") {
    close();
    return;
  }

  // Any other action name is a data topic matching a module key
  // (profile, banking, businesses, citizenResults, vehicleResults,
  // warrants, reports, notes, announcements, dispatchAlert).
  if (action === "dispatchAlert") {
    toast(`${data.type}: ${data.message}`);
    return;
  }

  const topicToModule = {
    profile: "profile",
    banking: "banking",
    businesses: "businesses",
    citizenResults: "citizens",
    vehicleResults: "vehicles",
    warrants: "warrants",
    reports: "reports",
    notes: "notes",
    announcements: "announcements",
  };

  const key = topicToModule[action];
  if (!key) return;

  latest[key] = data;

  if (activeModule === key) {
    const mod = MODULES[key];
    if (mod.onData) {
      mod.onData(data);
    } else {
      content.innerHTML = mod.render(data);
      if (mod.afterRender) mod.afterRender();
    }
  }
});

document.getElementById("closeBtn").addEventListener("click", close);

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") close();
});
