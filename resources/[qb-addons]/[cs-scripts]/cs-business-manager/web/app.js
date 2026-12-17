const isBrowser = !window.invokeNative;
const resourceName = isBrowser ? "cs-business-manager" : GetParentResourceName();

let state = null;

const app = document.getElementById("app");
const bizName = document.getElementById("bizName");
const bizBalance = document.getElementById("bizBalance");
const employeeList = document.getElementById("employeeList");
const hireRow = document.getElementById("hireRow");
const depositRow = document.getElementById("depositRow");
const withdrawRow = document.getElementById("withdrawRow");

function post(endpoint, data) {
  return fetch(`https://${resourceName}/${endpoint}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify(data || {}),
  }).catch(() => {});
}

function formatMoney(n) {
  return "$" + Math.floor(n).toLocaleString("en-US");
}

function render() {
  if (!state) return;

  bizName.textContent = state.business.label;
  bizBalance.textContent = formatMoney(state.balance);

  hireRow.style.display = state.canHire ? "flex" : "none";
  depositRow.style.display = state.canDeposit ? "flex" : "none";
  withdrawRow.style.display = state.canWithdraw ? "flex" : "none";

  employeeList.innerHTML = "";

  if (!state.employees.length) {
    employeeList.innerHTML = `<div class="empty">No employees yet.</div>`;
    return;
  }

  for (const emp of state.employees) {
    const row = document.createElement("div");
    row.className = "employee";

    const info = document.createElement("div");
    info.className = "employee-info";
    info.innerHTML = `<span class="employee-name">${emp.name}</span><span class="employee-grade">${emp.gradeLabel}</span>`;

    const actions = document.createElement("div");
    actions.className = "employee-actions";

    if (state.canPromote) {
      const promoteBtn = document.createElement("button");
      promoteBtn.className = "ghost";
      promoteBtn.textContent = "▲";
      promoteBtn.onclick = () => post("promote", { identifier: emp.identifier }).then(refresh);
      actions.appendChild(promoteBtn);

      const demoteBtn = document.createElement("button");
      demoteBtn.className = "ghost";
      demoteBtn.textContent = "▼";
      demoteBtn.onclick = () => post("demote", { identifier: emp.identifier }).then(refresh);
      actions.appendChild(demoteBtn);
    }

    if (state.canFire) {
      const fireBtn = document.createElement("button");
      fireBtn.className = "danger";
      fireBtn.textContent = "Fire";
      fireBtn.onclick = () => post("fire", { identifier: emp.identifier }).then(refresh);
      actions.appendChild(fireBtn);
    }

    row.appendChild(info);
    row.appendChild(actions);
    employeeList.appendChild(row);
  }
}

function refresh() {
  post("refresh");
}

function open() {
  app.classList.remove("hidden");
}

function close() {
  app.classList.add("hidden");
  post("close");
}

window.addEventListener("message", (event) => {
  const { action, data } = event.data;

  if (action === "open") {
    open();
  } else if (action === "close") {
    close();
  } else if (action === "overview") {
    state = data;
    render();
  }
});

document.getElementById("closeBtn").addEventListener("click", close);

document.querySelectorAll(".tab-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab-btn").forEach((b) => b.classList.remove("active"));
    document.querySelectorAll(".tab-panel").forEach((p) => p.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(btn.dataset.tab).classList.add("active");
  });
});

document.getElementById("hireBtn").addEventListener("click", () => {
  const input = document.getElementById("hireServerId");
  if (!input.value) return;
  post("hire", { serverId: input.value }).then(refresh);
  input.value = "";
});

document.getElementById("depositBtn").addEventListener("click", () => {
  const input = document.getElementById("depositAmount");
  if (!input.value) return;
  post("deposit", { amount: input.value }).then(refresh);
  input.value = "";
});

document.getElementById("withdrawBtn").addEventListener("click", () => {
  const input = document.getElementById("withdrawAmount");
  if (!input.value) return;
  post("withdraw", { amount: input.value }).then(refresh);
  input.value = "";
});

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") close();
});
