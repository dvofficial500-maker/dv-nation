/* DV Nation v1 additions: next-step buttons, calculators, sales book.
   Loads after the app's own scripts and uses its PAGES, ADV and show(). */
(function () {
  "use strict";
  if (typeof PAGES === "undefined" || typeof show !== "function") return;
  ["tools", "growth"].forEach(function (p) { if (PAGES.indexOf(p) < 0) PAGES.push(p); });
  if (typeof PAGE_META !== "undefined") {
    PAGE_META.tools = ["Business calculators | DV Nation", "Profit, break-even, EMI and selling price calculators."];
    PAGE_META.growth = ["Sales and udhaar book | DV Nation", "Keep sales, expenses and udhaar on your phone."];
  }
  function $(id) { return document.getElementById(id); }
  function num(id) { var v = parseFloat($(id).value); return isFinite(v) && v >= 0 ? v : NaN; }
  function rs(n) { return "₹" + Math.round(n).toLocaleString("en-IN"); }

  /* 1. One next step: open DV AI with the person's goal already sent. */
  document.querySelectorAll("[data-v1]").forEach(function (b) {
    b.addEventListener("click", function () {
      var msg = b.getAttribute("data-v1");
      if (typeof ADV !== "undefined" && ADV.opened && ADV.conv && !ADV.busy) {
        location.hash = "advisor";
        advSend(msg);
      } else {
        if (typeof ADV !== "undefined") ADV.pending = msg;
        location.hash = "advisor";
      }
    });
  });

  /* 2. Calculators */
  var calc = {
    profit: function () {
      var price = num("t-p-price"), cost = num("t-p-cost"), units = num("t-p-units"), fixed = num("t-p-fixed");
      if ([price, cost, units, fixed].some(isNaN)) return null;
      var sales = price * units, net = (price - cost) * units - fixed;
      return "Sales " + rs(sales) + ". " + (net >= 0 ? "Profit " : "Loss ") + rs(Math.abs(net)) +
        (sales ? " (" + (net / sales * 100).toFixed(1) + "% of sales)." : ".");
    },
    breakeven: function () {
      var fixed = num("t-b-fixed"), price = num("t-b-price"), cost = num("t-b-cost");
      if ([fixed, price, cost].some(isNaN)) return null;
      if (price <= cost) return "Selling price must be higher than cost, or you lose money on every unit.";
      var u = Math.ceil(fixed / (price - cost));
      return "Sell " + u.toLocaleString("en-IN") + " units a month (" + rs(u * price) + ") to cover your costs.";
    },
    emi: function () {
      var loan = num("t-e-loan"), rate = num("t-e-rate"), n = num("t-e-months");
      if ([loan, rate, n].some(isNaN) || n < 1) return null;
      var r = rate / 1200, emi = r ? loan * r * Math.pow(1 + r, n) / (Math.pow(1 + r, n) - 1) : loan / n;
      return "EMI " + rs(emi) + " a month. Total interest " + rs(emi * n - loan) + ".";
    },
    price: function () {
      var cost = num("t-s-cost"), m = num("t-s-margin"), gst = num("t-s-gst");
      if ([cost, m].some(isNaN) || m >= 100) return null;
      var base = cost / (1 - m / 100);
      return "Sell at " + rs(base) + " before GST" + (isNaN(gst) ? "." : ", " + rs(base * (1 + gst / 100)) + " with GST.");
    }
  };
  document.querySelectorAll("[data-calc]").forEach(function (f) {
    f.addEventListener("submit", function (e) {
      e.preventDefault();
      f.querySelector("[data-out]").textContent =
        calc[f.getAttribute("data-calc")]() || "Fill in every box with a valid number.";
    });
  });

  /* 3. Sales, expense and udhaar book (this device only) */
  var KEY = "dvn_growth";
  var NAMES = { sale: "Sale", expense: "Expense", given: "Udhaar given", back: "Udhaar received back" };
  function load() {
    try { var a = JSON.parse(localStorage.getItem(KEY)); return Array.isArray(a) ? a : []; } catch (e) { return []; }
  }
  function save(a) {
    try { localStorage.setItem(KEY, JSON.stringify(a)); return true; }
    catch (e) { if (typeof toast === "function") toast("Could not save on this device."); return false; }
  }
  function render() {
    var a = load(), month = new Date().toISOString().slice(0, 7);
    var t = { sale: 0, expense: 0 }, udhaar = 0;
    a.forEach(function (x) {
      if (x.type === "given") udhaar += x.amt;
      else if (x.type === "back") udhaar -= x.amt;
      else if (x.date.slice(0, 7) === month) t[x.type] += x.amt;
    });
    $("gbTotals").textContent = "This month: sales " + rs(t.sale) + ", expense " + rs(t.expense) +
      ", difference " + rs(t.sale - t.expense) + ". Udhaar still to receive " + rs(udhaar) + ".";
    var list = $("gbList");
    list.textContent = "";
    a.slice().reverse().slice(0, 100).forEach(function (x) {
      var row = document.createElement("p"), del = document.createElement("button");
      row.textContent = x.date + " · " + (NAMES[x.type] || x.type) + " · " + rs(x.amt) + (x.note ? " · " + x.note : "") + " ";
      del.type = "button"; del.className = "link"; del.textContent = "Delete";
      del.addEventListener("click", function () {
        if (!window.confirm("Delete this entry?")) return;
        save(load().filter(function (y) { return y.id !== x.id; })); render();
      });
      row.appendChild(del); list.appendChild(row);
    });
  }
  $("gbForm").addEventListener("submit", function (e) {
    e.preventDefault();
    var amt = num("gb-amt");
    if (!(amt > 0)) return;
    var a = load(), d = new Date();
    d.setMinutes(d.getMinutes() - d.getTimezoneOffset());
    a.push({ id: Date.now(), date: d.toISOString().slice(0, 10), type: $("gb-type").value, amt: amt, note: $("gb-note").value.trim() });
    if (save(a)) { $("gb-amt").value = ""; $("gb-note").value = ""; render(); }
  });
  $("gbExport").addEventListener("click", function () {
    var rows = [["date", "type", "amount", "note"]].concat(load().map(function (x) {
      return [x.date, NAMES[x.type] || x.type, x.amt, x.note || ""];
    }));
    var csv = rows.map(function (r) {
      return r.map(function (v) {
        var s = String(v);
        if (/^[=+\-@]/.test(s)) s = "'" + s;
        return '"' + s.replace(/"/g, '""') + '"';
      }).join(",");
    }).join("\n");
    var a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
    a.download = "dv-nation-book.csv";
    document.body.appendChild(a); a.click(); a.remove();
  });
  render();

  /* Opened straight on #tools or #growth: route again now that they exist. */
  if (/^#(tools|growth)$/.test(location.hash)) show(location.hash.slice(1));
})();
