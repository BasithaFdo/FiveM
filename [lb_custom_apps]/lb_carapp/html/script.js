const RESOURCE_NAME = "lb_carapp";
const PROTOCOL_VERSION = 1;
const PAGE_SIZE = 40;
const params = new URLSearchParams(window.location.search);
const APP_ID = params.get("skyPhoneAppId") || "lb-carapp";

const state = {
  vehicles: [],
  activeCategory: "all",
  statusFilter: "all",
  sortBy: "name",
  search: "",
  visibleLimit: PAGE_SIZE,
  previewActive: false,
  isSaving: false,
  isSpawning: false,
  startingModels: {},
};

const els = {
  vehicleCount: document.getElementById("vehicle-count"),
  refreshBtn: document.getElementById("refresh-btn"),
  openAddBtn: document.getElementById("open-add-btn"),
  searchInput: document.getElementById("search-input"),
  statusPills: document.getElementById("status-pills"),
  bottomNav: document.getElementById("bottom-nav"),
  sortSelect: document.getElementById("sort-select"),
  categoryStrip: document.getElementById("category-strip"),
  appContent: document.getElementById("app-content"),
  carsList: document.getElementById("cars-list"),
  emptyState: document.getElementById("empty-state"),
  previewBar: document.getElementById("preview-bar"),
  endPreviewBtn: document.getElementById("end-preview-btn"),
  formSheet: document.getElementById("form-sheet"),
  formTitle: document.getElementById("form-title"),
  closeFormBtn: document.getElementById("close-form-btn"),
  carForm: document.getElementById("car-form"),
  fieldId: document.getElementById("field-id"),
  fieldBrand: document.getElementById("field-brand"),
  fieldModel: document.getElementById("field-model"),
  fieldLabel: document.getElementById("field-label"),
  fieldCategory: document.getElementById("field-category"),
  fieldPrice: document.getElementById("field-price"),
  saveCarBtn: document.getElementById("save-car-btn"),
  toast: document.getElementById("toast"),
};

let toastTimer = null;

function showToast(message, isError = false) {
  els.toast.textContent = message;
  els.toast.classList.toggle("error", isError);
  els.toast.classList.remove("hidden");
  if (toastTimer) clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    els.toast.classList.add("hidden");
  }, 2600);
}

async function nuiPost(endpoint, payload = {}) {
  const res = await fetch(`https://${RESOURCE_NAME}/${endpoint}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  return res.json();
}

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function formatPrice(price) {
  const num = Number(price || 0);
  if (num <= 0) return "Free";
  return `$${num.toLocaleString()}`;
}

function getCategories() {
  const seen = new Set();
  const list = ["all"];
  for (const v of state.vehicles) {
    const cat = String(v.category || "custom").trim().toLowerCase();
    if (cat && !seen.has(cat)) {
      seen.add(cat);
      list.push(cat);
    }
  }
  return list;
}

function setVehicles(vehicles) {
  state.vehicles = Array.isArray(vehicles) ? vehicles : [];
  if (!getCategories().includes(state.activeCategory)) {
    state.activeCategory = "all";
  }
  render();
}

function renderCategories() {
  const categories = getCategories();
  els.categoryStrip.innerHTML = "";

  for (const cat of categories) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = `cat-pill${state.activeCategory === cat ? " active" : ""}`;
    btn.textContent = cat === "all" ? "All" : cat.charAt(0).toUpperCase() + cat.slice(1);
    btn.addEventListener("click", () => {
      state.activeCategory = cat;
      state.visibleLimit = PAGE_SIZE;
      renderCategories();
      renderVehicles();
    });
    els.categoryStrip.appendChild(btn);
  }
}

function renderVehicles() {
  const query = state.search.trim().toLowerCase();

  let filtered = state.vehicles.filter((v) => {
    const cat = String(v.category || "custom").trim().toLowerCase();
    const matchCat = state.activeCategory === "all" || cat === state.activeCategory;
    const matchStatus =
      state.statusFilter === "all" ||
      (state.statusFilter === "started" && v.started) ||
      (state.statusFilter === "stopped" && !v.started);
    const matchSearch =
      !query ||
      String(v.brand || "").toLowerCase().includes(query) ||
      String(v.label || "").toLowerCase().includes(query) ||
      String(v.model || "").toLowerCase().includes(query) ||
      cat.includes(query);
    return matchCat && matchStatus && matchSearch;
  });

  if (state.sortBy === "price-asc") {
    filtered = [...filtered].sort((a, b) => Number(a.price || 0) - Number(b.price || 0));
  } else if (state.sortBy === "price-desc") {
    filtered = [...filtered].sort((a, b) => Number(b.price || 0) - Number(a.price || 0));
  }

  const onlineCount = state.vehicles.filter((v) => v.started).length;
  els.vehicleCount.textContent = `${state.vehicles.length} vehicles · ${onlineCount} online`;
  els.carsList.innerHTML = "";
  els.emptyState.classList.toggle("hidden", filtered.length > 0);

  const slice = filtered.slice(0, state.visibleLimit);
  for (const car of slice) {
    const isStarted = car.started === true;
    const isStarting = Boolean(state.startingModels[car.model]);
    const card = document.createElement("div");
    card.className = "car-card";
    card.innerHTML = `
      <div class="car-top">
        <div class="car-badges">
          <span class="badge-brand">${escapeHtml(car.brand || "CUSTOM")}</span>
          <span class="badge-cat">${escapeHtml(car.category || "custom")}</span>
          <span class="badge-state ${isStarted ? "is-online" : "is-stopped"}">${isStarted ? "Online" : escapeHtml(car.resourceState || "Stopped")}</span>
        </div>
        <button type="button" class="edit-link">Edit</button>
      </div>
      <div class="car-main">
        <div class="car-title-wrap">
          <h3 class="car-title">${escapeHtml(car.label || car.model)}</h3>
          <p class="car-model">${escapeHtml(car.model)}</p>
        </div>
        <span class="car-price">${formatPrice(car.price)}</span>
      </div>
      <div class="car-actions">
        ${!isStarted ? `<button type="button" class="btn-start" ${isStarting ? "disabled" : ""}>${isStarting ? "Starting..." : "Start TX"}</button>` : ""}
        <button type="button" class="btn-secondary preview-btn">Preview</button>
        <button type="button" class="btn-primary spawn-btn">Spawn</button>
      </div>
    `;

    card.querySelector(".edit-link").addEventListener("click", () => openForm(car));
    const startBtn = card.querySelector(".btn-start");
    if (startBtn) {
      startBtn.addEventListener("click", async () => {
        if (state.startingModels[car.model]) return;
        state.startingModels[car.model] = true;
        renderVehicles();
        await nuiPost("startCarResource", { model: car.model });
      });
    }
    card.querySelector(".preview-btn").addEventListener("click", async () => {
      const res = await nuiPost("previewCar", { model: car.model });
      if (res && res.success === false) {
        showToast(res.message || "Preview failed.", true);
      }
    });
    card.querySelector(".spawn-btn").addEventListener("click", async () => {
      if (state.isSpawning) return;
      state.isSpawning = true;
      try {
        await nuiPost("spawnCar", { model: car.model });
      } finally {
        setTimeout(() => {
          state.isSpawning = false;
        }, 1500);
      }
    });

    els.carsList.appendChild(card);
  }

  if (filtered.length > state.visibleLimit) {
    const moreBtn = document.createElement("button");
    moreBtn.type = "button";
    moreBtn.className = "load-more-btn";
    moreBtn.textContent = `Show more (${filtered.length - state.visibleLimit} remaining)`;
    moreBtn.addEventListener("click", () => {
      state.visibleLimit += PAGE_SIZE;
      renderVehicles();
    });
    els.carsList.appendChild(moreBtn);
  }
}

function renderPreviewBar() {
  els.previewBar.classList.toggle("hidden", !state.previewActive);
  els.appContent.classList.toggle("has-preview", state.previewActive);
}

function render() {
  renderCategories();
  renderVehicles();
  renderPreviewBar();
}

function openForm(car = null) {
  const isEdit = Boolean(car);
  els.formTitle.textContent = isEdit ? "Edit Vehicle" : "Add Vehicle";
  els.fieldId.value = isEdit ? String(car.id || "") : "";
  els.fieldBrand.value = isEdit ? String(car.brand || "") : "";
  els.fieldModel.value = isEdit ? String(car.model || "") : "";
  els.fieldModel.disabled = isEdit;
  els.fieldLabel.value = isEdit ? String(car.label || "") : "";
  els.fieldCategory.value = isEdit ? String(car.category || "") : "";
  els.fieldPrice.value = isEdit ? String(car.price ?? 0) : "";
  els.saveCarBtn.disabled = false;
  els.saveCarBtn.textContent = isEdit ? "Save Changes" : "Add Vehicle";
  els.formSheet.classList.remove("hidden");
}

function closeForm() {
  els.formSheet.classList.add("hidden");
  state.isSaving = false;
  els.saveCarBtn.disabled = false;
}

els.searchInput.addEventListener("input", (e) => {
  state.search = e.target.value;
  state.visibleLimit = PAGE_SIZE;
  renderVehicles();
});

els.refreshBtn.addEventListener("click", async () => {
  showToast("Refreshing vehicles...");
  try {
    const res = await nuiPost("getCars");
    if (res && res.ok && Array.isArray(res.vehicles)) {
      setVehicles(res.vehicles);
    }
  } catch {
    await nuiPost("refreshCars");
  }
});

function setStatusFilter(nextStatus) {
  state.statusFilter = nextStatus;
  state.visibleLimit = PAGE_SIZE;
  els.statusPills.querySelectorAll(".status-pill").forEach((b) => b.classList.toggle("active", b.dataset.status === nextStatus));
  els.bottomNav.querySelectorAll(".nav-item").forEach((b) => b.classList.toggle("active", b.dataset.nav === nextStatus));
  renderVehicles();
}

els.statusPills.addEventListener("click", (e) => {
  const btn = e.target.closest(".status-pill");
  if (!btn) return;
  setStatusFilter(btn.dataset.status);
});

els.bottomNav.addEventListener("click", (e) => {
  const btn = e.target.closest(".nav-item");
  if (!btn) return;
  const target = btn.dataset.nav;
  if (target === "add") {
    openForm(null);
    return;
  }
  setStatusFilter(target);
});

els.sortSelect.addEventListener("change", (e) => {
  state.sortBy = e.target.value;
  state.visibleLimit = PAGE_SIZE;
  renderVehicles();
});

els.openAddBtn.addEventListener("click", () => openForm(null));
els.closeFormBtn.addEventListener("click", closeForm);
els.formSheet.addEventListener("click", (e) => {
  if (e.target === els.formSheet) closeForm();
});

els.endPreviewBtn.addEventListener("click", async () => {
  await nuiPost("closePreview");
});

els.carForm.addEventListener("submit", async (e) => {
  e.preventDefault();
  if (state.isSaving) return;

  const id = els.fieldId.value ? Number(els.fieldId.value) : null;
  const payload = {
    id,
    brand: els.fieldBrand.value.trim(),
    model: els.fieldModel.value.trim(),
    label: els.fieldLabel.value.trim(),
    category: els.fieldCategory.value.trim(),
    price: Number(els.fieldPrice.value || 0),
  };

  state.isSaving = true;
  els.saveCarBtn.disabled = true;
  els.saveCarBtn.textContent = "Saving...";

  try {
    await nuiPost(id ? "editCar" : "addCar", payload);
  } catch {
    state.isSaving = false;
    els.saveCarBtn.disabled = false;
    els.saveCarBtn.textContent = id ? "Save Changes" : "Add Vehicle";
    showToast("Failed to save vehicle.", true);
  }
});

window.addEventListener("message", (event) => {
  const msg = event.data;
  if (!msg || typeof msg !== "object") return;

  if (msg.type === "sky-phone-app:context" && msg.context) {
    if (msg.context.colorScheme) {
      document.body.setAttribute("data-theme", msg.context.colorScheme === "dark" ? "dark" : "light");
    }
    if (msg.context.safeArea) {
      document.documentElement.style.setProperty("--safe-top", `${msg.context.safeArea.top ?? 12}px`);
      document.documentElement.style.setProperty("--safe-bottom", `${msg.context.safeArea.bottom ?? 12}px`);
    }
    return;
  }

  if (msg.type === "sky-phone-app:message" && msg.payload) {
    const { action, data } = msg.payload;
    if (action === "setVehicles") {
      setVehicles(data && data.vehicles);
    } else if (action === "previewMode") {
      state.previewActive = Boolean(data && data.active);
      renderPreviewBar();
    } else if (action === "startResourceResult") {
      const result = (data && data.result) || {};
      if (result.model) {
        delete state.startingModels[result.model];
      }
      nuiPost("getCars")
        .then((res) => {
          if (res && res.ok && Array.isArray(res.vehicles)) {
            setVehicles(res.vehicles);
          } else {
            renderVehicles();
          }
        })
        .catch(() => renderVehicles());
      if (result.message) {
        showToast(result.message, !result.success);
      }
    } else if (action === "addVehicleResult" || action === "editVehicleResult") {
      state.isSaving = false;
      els.saveCarBtn.disabled = false;
      const result = (data && data.result) || {};
      if (result.success) {
        closeForm();
        nuiPost("getCars")
          .then((res) => {
            if (res && res.ok && Array.isArray(res.vehicles)) {
              setVehicles(res.vehicles);
            }
          })
          .catch(() => {});
        showToast(result.message || "Saved.");
      } else {
        els.saveCarBtn.textContent = els.fieldId.value ? "Save Changes" : "Add Vehicle";
        showToast(result.message || "Operation failed.", true);
      }
    }
  }
});

window.parent.postMessage(
  {
    type: "sky-phone-app:ready",
    appId: APP_ID,
    protocolVersion: PROTOCOL_VERSION,
  },
  "*"
);

nuiPost("getCars")
  .then((res) => {
    if (res && res.ok && Array.isArray(res.vehicles)) {
      setVehicles(res.vehicles);
    }
  })
  .catch(() => {});

if (typeof globalThis.onNuiEvent === 'function') {
    globalThis.onNuiEvent('sky-phone-app:message', payload => {
        window.dispatchEvent(new MessageEvent('message', { data: { type: 'sky-phone-app:message', payload } }));
    });
}
