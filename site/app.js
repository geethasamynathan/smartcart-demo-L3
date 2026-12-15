const $ = (id) => document.getElementById(id),
  money = (n) =>
    new Intl.NumberFormat("en-IN", {
      style: "currency",
      currency: "INR",
    }).format(n);

    const demoValue=;
function read(key, fallback) {
  try {
    const v = JSON.parse(localStorage.getItem(key));
    return Array.isArray(v) ? v : fallback;
  } catch {
    return fallback;
  }
}
const products = PRODUCTS,
  cart = new Map(
    read("sc-cart", []).filter(
      (x) =>
        Array.isArray(x) &&
        products.some((p) => p.id === x[0]) &&
        Number.isInteger(x[1]) &&
        x[1] > 0 &&
        x[1] <= 10,
    ),
  );
let orders = read("sc-orders", []).filter(
  (o) => o && typeof o.id === "string" && Number.isFinite(o.total),
);
function save(key, value) {
  localStorage.setItem(key, JSON.stringify(value));
}
function el(tag, text, parent) {
  const n = document.createElement(tag);
  n.textContent = text;
  parent.append(n);
  return n;
}
function render() {
  $("products").replaceChildren();
  const filtered = products.filter(
    (p) =>
      p.name.toLowerCase().includes($("search").value.toLowerCase()) &&
      ($("category").value === "All" || p.category === $("category").value),
  );
  if (!filtered.length) el("p", "No matching products", $("products"));
  for (const p of filtered) {
    const card = el("div", "", $("products"));
    card.className = "product";
    el("h3", p.name, card);
    el("p", p.category, card);
    el("p", money(p.price), card);
    el("button", "Add to cart", card).onclick = () => {
      cart.set(p.id, Math.min(10, (cart.get(p.id) || 0) + 1));
      renderCart();
    };
  }
}
function totals() {
  const subtotal = [...cart].reduce(
    (s, [id, q]) => s + products.find((p) => p.id === id).price * q * 100,
    0,
  );
  const tax = Math.round((subtotal * 18) / 100);
  return { subtotal, tax, total: subtotal + tax };
}
function renderCart() {
  $("cart").replaceChildren();
  for (const [id, qty] of cart) {
    const p = products.find((p) => p.id === id);
    const row = el("div", "", $("cart"));
    el("span", `${p.name} × ${qty}`, row);
    el("button", "+", row).onclick = () => {
      cart.set(id, Math.min(10, qty + 1));
      renderCart();
    };
    el("button", "−", row).onclick = () => {
      qty === 1 ? cart.delete(id) : cart.set(id, qty - 1);
      renderCart();
    };
    el("button", "Remove", row).onclick = () => {
      cart.delete(id);
      renderCart();
    };
  }
  const t = totals();
  $("total").textContent =
    `Subtotal ${money(t.subtotal / 100)} | GST ${money(t.tax / 100)} | Total ${money(t.total / 100)}`;
  try {
    save("sc-cart", [...cart]);
  } catch {
    $("message").textContent = "Browser storage unavailable";
  }
}
function history() {
  $("orders").replaceChildren();
  for (const o of [...orders].reverse()) {
    const row = el(
      "p",
      `${o.id} — ${money(o.total)} — ${o.cancelled ? "Cancelled" : "Confirmed"}`,
      $("orders"),
    );
    if (!o.cancelled)
      el("button", "Cancel", row).onclick = () => {
        if (confirm("Cancel this demo order?")) {
          const next = orders.map((x) =>
            x.id === o.id ? { ...x, cancelled: true } : x,
          );
          try {
            save("sc-orders", next);
            orders = next;
            history();
          } catch {
            $("message").textContent = "Storage unavailable";
          }
        }
      };
  }
}
$("search").oninput = render;
$("category").onchange = render;
$("checkout").onsubmit = (e) => {
  e.preventDefault();
  const start = Date.now();
  try {
    if (!cart.size || !$("name").value.trim())
      throw Error("Add products and enter a fictional customer name");
    const o = {
      id: "SC-" + Date.now() + "-" + hex(4),
      total: totals().total / 100,
      cancelled: false,
    };
    const next = [...orders, o];
    save("sc-orders", next);
    orders = next;
    cart.clear();
    renderCart();
    history();
    $("message").textContent = `Order ${o.id} confirmed: ${money(o.total)}`;
    reportOperation("checkout", "success", start);
  } catch (err) {
    $("message").textContent = err.message;
    reportOperation("checkout", "failure", start);
  }
};
for (const c of new Set(products.map((p) => p.category)))
  el("option", c, $("category"));
render();
renderCart();
history();
