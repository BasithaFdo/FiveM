const RESOURCE_NAME = "lb_shop";
const PROTOCOL_VERSION = 1;
const PAGE_SIZE = 60;
const params = new URLSearchParams(window.location.search);
const APP_ID = params.get("skyPhoneAppId") || "shop-247";

const state = {
  currency: "$",
  paymentMethod: "bank",
  allowCash: true,
  allowBank: true,
  maxQuantity: 25,
  categories: [],
  items: [],
  balances: { bank: 0, cash: 0 },
  activeCategory: "all",
  search: "",
  visibleLimit: PAGE_SIZE,
  cart: {},
  isSubmitting: false,
};

const els = {
  balancePill: document.getElementById("balance-pill"),
  categoryStrip: document.getElementById("category-strip"),
  searchWrap: document.getElementById("search-wrap"),
  searchInput: document.getElementById("search-input"),
  itemsGrid: document.getElementById("items-grid"),
  appContent: document.getElementById("app-content"),
  emptyState: document.getElementById("empty-state"),
  cartBar: document.getElementById("cart-bar"),
  bottomNav: document.getElementById("bottom-nav"),
  navBagCount: document.getElementById("nav-bag-count"),
  cartCount: document.getElementById("cart-count"),
  cartTotal: document.getElementById("cart-total"),
  openCartBtn: document.getElementById("open-cart-btn"),
  closeCartBtn: document.getElementById("close-cart-btn"),
  cartSheet: document.getElementById("cart-sheet"),
  cartItems: document.getElementById("cart-items"),
  paymentToggle: document.getElementById("payment-toggle"),
  sheetTotal: document.getElementById("sheet-total"),
  checkoutBtn: document.getElementById("checkout-btn"),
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

function formatMoney(amount) {
  return `${state.currency}${Number(amount || 0).toLocaleString()}`;
}

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function applyState(data) {
  if (!data) return;
  if (data.currency) state.currency = data.currency;
  if (typeof data.allowCash === "boolean") state.allowCash = data.allowCash;
  if (typeof data.allowBank === "boolean") state.allowBank = data.allowBank;
  if (data.defaultPaymentMethod && !state._userPickedPayment) {
    state.paymentMethod = data.defaultPaymentMethod;
  }
  if (data.maxQuantity) state.maxQuantity = data.maxQuantity;
  if (Array.isArray(data.categories)) state.categories = data.categories;
  if (Array.isArray(data.items)) state.items = data.items;
  if (data.balances) state.balances = data.balances;

  render();
}

function getCartTotals() {
  let count = 0;
  let total = 0;
  const lines = [];
  for (const item of state.items) {
    const qty = state.cart[item.id] || 0;
    if (qty > 0) {
      count += qty;
      total += qty * item.price;
      lines.push({ item, qty });
    }
  }
  return { count, total, lines };
}

function setQty(itemId, value, skipFullRender = false) {
  const parsed = Number.parseInt(value, 10);
  const next = Number.isFinite(parsed) ? Math.max(0, Math.min(state.maxQuantity, parsed)) : 0;
  if (next === 0) {
    delete state.cart[itemId];
  } else {
    state.cart[itemId] = next;
  }
  renderCartBar();
  if (!skipFullRender) {
    renderItems();
    if (!els.cartSheet.classList.contains("hidden")) {
      renderCartSheet();
    }
  } else if (!els.cartSheet.classList.contains("hidden")) {
    const { total } = getCartTotals();
    els.sheetTotal.textContent = formatMoney(total);
    els.checkoutBtn.textContent = state.isSubmitting ? "Processing..." : `Pay ${formatMoney(total)}`;
  }
  return next;
}

function updateQty(itemId, delta) {
  const current = state.cart[itemId] || 0;
  setQty(itemId, current + delta, false);
}

function bindQtyInput(input, itemId) {
  if (!input) return;
  input.addEventListener("focus", () => input.select());
  input.addEventListener("input", () => {
    const raw = input.value.replace(/[^\d]/g, "");
    if (raw === "") {
      setQty(itemId, 0, true);
      return;
    }
    const clamped = setQty(itemId, raw, true);
    if (String(clamped) !== input.value) {
      input.value = String(clamped);
    }
  });
  input.addEventListener("change", () => setQty(itemId, input.value, false));
  input.addEventListener("blur", () => setQty(itemId, input.value, false));
  input.addEventListener("keydown", (e) => {
    if (e.key === "Enter") {
      input.blur();
    }
  });
}

function renderBalances() {
  els.balancePill.textContent = `Bank ${formatMoney(state.balances.bank)} · Cash ${formatMoney(state.balances.cash)}`;
}

function renderCategories() {
  els.categoryStrip.innerHTML = "";
  const counts = {};
  for (const item of state.items) {
    const c = item.category || "other";
    counts[c] = (counts[c] || 0) + 1;
  }

  const visibleCats = state.categories.filter(
    (cat) => cat.id === "all" || (counts[cat.id] || 0) > 0
  );
  if (!visibleCats.some((c) => c.id === state.activeCategory)) {
    state.activeCategory = "all";
  }

  for (const cat of visibleCats) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = `cat-pill${state.activeCategory === cat.id ? " active" : ""}`;
    btn.textContent = cat.label;
    btn.addEventListener("click", () => {
      state.activeCategory = cat.id;
      state.visibleLimit = PAGE_SIZE;
      renderCategories();
      renderItems();
    });
    els.categoryStrip.appendChild(btn);
  }
}

function renderItems() {
  const query = state.search.trim().toLowerCase();
  const filtered = state.items.filter((item) => {
    const matchCategory = state.activeCategory === "all" || item.category === state.activeCategory;
    const matchSearch =
      !query ||
      item.name.toLowerCase().includes(query) ||
      item.id.toLowerCase().includes(query) ||
      (item.description && item.description.toLowerCase().includes(query));
    return matchCategory && matchSearch;
  });

  els.itemsGrid.innerHTML = "";
  const existingMore = document.getElementById("load-more-btn");
  if (existingMore) existingMore.remove();

  els.emptyState.classList.toggle("hidden", filtered.length > 0);

  const slice = filtered.slice(0, state.visibleLimit);
  for (const item of slice) {
    const qty = state.cart[item.id] || 0;
    const card = document.createElement("div");
    card.className = "item-card";

    const iconHtml = item.image
      ? `<img class="item-img" src="${escapeHtml(item.image)}" alt="" onerror="this.outerHTML='<span class=\\'item-emoji-fallback\\'>${escapeHtml(item.emoji || "📦")}</span>'" />`
      : escapeHtml(item.emoji || "📦");

    card.innerHTML = `
      <div class="item-media">${iconHtml}</div>
      <div class="item-body">
        <div class="item-name">${escapeHtml(item.name)}</div>
        <div class="item-desc">${escapeHtml(item.description || item.id)}</div>
      </div>
      <div class="item-bottom">
        <span class="item-price">${formatMoney(item.price)}</span>
        <div class="qty-controls">
          ${qty > 0 ? `<button type="button" class="qty-btn minus">−</button><input type="text" inputmode="numeric" class="qty-input" value="${qty}" aria-label="Quantity">` : ""}
          <button type="button" class="qty-btn add">+</button>
        </div>
      </div>
    `;

    const minusBtn = card.querySelector(".minus");
    if (minusBtn) minusBtn.addEventListener("click", () => updateQty(item.id, -1));
    bindQtyInput(card.querySelector(".qty-input"), item.id);
    card.querySelector(".add").addEventListener("click", () => updateQty(item.id, 1));
    els.itemsGrid.appendChild(card);
  }

  if (filtered.length > state.visibleLimit) {
    const moreBtn = document.createElement("button");
    moreBtn.id = "load-more-btn";
    moreBtn.type = "button";
    moreBtn.className = "load-more-btn";
    moreBtn.textContent = `Show more (${filtered.length - state.visibleLimit} remaining)`;
    moreBtn.addEventListener("click", () => {
      state.visibleLimit += PAGE_SIZE;
      renderItems();
    });
    els.itemsGrid.parentElement.appendChild(moreBtn);
  }
}

function renderCartBar() {
  const { count, total } = getCartTotals();
  const show = count > 0;
  els.cartBar.classList.toggle("hidden", !show);
  els.appContent.classList.toggle("has-cart", show);
  els.cartCount.textContent = String(count);
  els.cartTotal.textContent = formatMoney(total);
  els.navBagCount.textContent = String(count);
  els.navBagCount.classList.toggle("hidden", count === 0);
  els.bottomNav.querySelectorAll(".nav-item").forEach((b) => {
    b.classList.toggle("active", b.dataset.nav === state.activeCategory || (state.activeCategory !== "weapons" && b.dataset.nav === "all"));
  });
}

function renderCartSheet() {
  const { lines, total } = getCartTotals();
  els.cartItems.innerHTML = "";

  if (lines.length === 0) {
    els.cartSheet.classList.add("hidden");
    return;
  }

  for (const { item, qty } of lines) {
    const row = document.createElement("div");
    row.className = "cart-row";
    row.innerHTML = `
      <div class="cart-row-text">
        <div class="cart-row-info">${escapeHtml(item.emoji || "📦")} ${escapeHtml(item.name)}</div>
        <div class="cart-row-sub">${formatMoney(item.price)} each</div>
      </div>
      <div class="qty-controls">
        <button type="button" class="qty-btn minus">−</button>
        <input type="text" inputmode="numeric" class="qty-input" value="${qty}" aria-label="Quantity">
        <button type="button" class="qty-btn add">+</button>
      </div>
    `;
    row.querySelector(".minus").addEventListener("click", () => updateQty(item.id, -1));
    bindQtyInput(row.querySelector(".qty-input"), item.id);
    row.querySelector(".add").addEventListener("click", () => updateQty(item.id, 1));
    els.cartItems.appendChild(row);
  }

  els.sheetTotal.textContent = formatMoney(total);

  for (const btn of els.paymentToggle.querySelectorAll(".pay-btn")) {
    const method = btn.dataset.method;
    const allowed = method === "cash" ? state.allowCash : state.allowBank;
    btn.classList.toggle("hidden", !allowed);
    btn.classList.toggle("active", state.paymentMethod === method);
  }

  els.checkoutBtn.disabled = state.isSubmitting;
  els.checkoutBtn.textContent = state.isSubmitting ? "Processing..." : `Pay ${formatMoney(total)}`;
}

function render() {
  renderBalances();
  renderCategories();
  renderItems();
  renderCartBar();
}

els.searchInput.addEventListener("input", (e) => {
  state.search = e.target.value;
  state.visibleLimit = PAGE_SIZE;
  renderItems();
});

els.openCartBtn.addEventListener("click", () => {
  els.cartSheet.classList.remove("hidden");
  renderCartSheet();
});

els.bottomNav.addEventListener("click", (e) => {
  const btn = e.target.closest(".nav-item");
  if (!btn) return;
  const target = btn.dataset.nav;
  if (target === "bag") {
    const { count } = getCartTotals();
    if (count === 0) {
      showToast("Your order is empty.");
      return;
    }
    els.cartSheet.classList.remove("hidden");
    renderCartSheet();
    return;
  }
  state.activeCategory = target;
  state.visibleLimit = PAGE_SIZE;
  renderCategories();
  renderItems();
  renderCartBar();
});

els.closeCartBtn.addEventListener("click", () => {
  els.cartSheet.classList.add("hidden");
});

els.cartSheet.addEventListener("click", (e) => {
  if (e.target === els.cartSheet) {
    els.cartSheet.classList.add("hidden");
  }
});

els.paymentToggle.addEventListener("click", (e) => {
  const btn = e.target.closest(".pay-btn");
  if (!btn) return;
  state.paymentMethod = btn.dataset.method;
  state._userPickedPayment = true;
  renderCartSheet();
});

els.checkoutBtn.addEventListener("click", async () => {
  if (state.isSubmitting) return;
  const { lines } = getCartTotals();
  if (lines.length === 0) return;

  state.isSubmitting = true;
  renderCartSheet();

  try {
    await nuiPost("shop:checkout", {
      paymentMethod: state.paymentMethod,
      items: lines.map((line) => ({ id: line.item.id, quantity: line.qty })),
    });
  } catch (err) {
    state.isSubmitting = false;
    renderCartSheet();
    showToast("Failed to send order.", true);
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
    const payload = msg.payload;
    if (payload.type === "shop:state") {
      applyState(payload.data);
    } else if (payload.type === "shop:checkoutResult") {
      state.isSubmitting = false;
      const res = payload.data || {};
      if (res.balances) state.balances = res.balances;
      if (res.success) {
        state.cart = {};
        els.cartSheet.classList.add("hidden");
        render();
        showToast(`Order placed! Paid ${formatMoney(res.total)}`);
      } else {
        renderBalances();
        renderCartSheet();
        showToast(res.error || "Order failed.", true);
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

Promise.all([nuiPost("shop:getData"), nuiPost("shop:getCatalog")])
  .then(([metaRes, catRes]) => {
    const merged = { ...(metaRes && metaRes.data ? metaRes.data : {}) };
    if (catRes && Array.isArray(catRes.items)) merged.items = catRes.items;
    if (catRes && catRes.balances) merged.balances = catRes.balances;
    applyState(merged);
  })
  .catch(() => {});

if (typeof globalThis.onNuiEvent === 'function') {
    globalThis.onNuiEvent('sky-phone-app:message', payload => {
        window.dispatchEvent(new MessageEvent('message', { data: { type: 'sky-phone-app:message', payload } }));
    });
}
