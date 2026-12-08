// BB's Wish List website: look up a character through the Worker and show an import code.
(function () {
  "use strict";

  var SLOT_NAMES = {
    1: "Head", 2: "Neck", 3: "Shoulder", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet", 9: "Wrist", 10: "Hands",
    11: "Finger 1", 12: "Finger 2", 13: "Trinket 1", 14: "Trinket 2", 15: "Back", 16: "Main Hand", 17: "Off Hand", 18: "Ranged",
  };
  var QUALITIES = ["poor", "common", "uncommon", "rare", "epic", "legendary"];

  var $ = function (id) { return document.getElementById(id); };
  var form = $("lookup"), status = $("status"), result = $("result"), go = $("go");
  var workerUrl = ((window.BBWL_CONFIG && window.BBWL_CONFIG.workerUrl) || "").replace(/\/+$/, "");

  function showStatus(message, isError) {
    status.textContent = message;
    status.classList.toggle("error", Boolean(isError));
    status.hidden = !message;
  }

  function age(seconds) {
    var d = Math.max(0, Math.floor(Date.now() / 1000) - seconds);
    if (d < 3600) return Math.max(1, Math.round(d / 60)) + " min ago";
    if (d < 86400) return Math.round(d / 3600) + " h ago";
    var days = Math.round(d / 86400);
    return days + (days === 1 ? " day ago" : " days ago");
  }

  // Tells Wowhead's tooltip script (if it loaded) about the links that were just added.
  function refreshTooltips() {
    try {
      if (window.$WowheadPower && window.$WowheadPower.refreshLinks) window.$WowheadPower.refreshLinks();
    } catch (e) { /* tooltips are optional */ }
  }

  function render(data) {
    $("charName").textContent = data.name;
    var line = "Level " + data.level + " " + [data.race, data.className].filter(Boolean).join(" ");
    if (data.specName) line += " · " + data.specName + " (" + data.talents.join("/") + ")";
    else line += " · no talent points found";
    if (data.faction) line += " · " + data.faction;
    $("charLine").textContent = line + " · " + data.region.toUpperCase();
    $("charAge").textContent = data.armoryTime
      ? "Armory last updated " + age(data.armoryTime) + ". If the gear looks old, ask them to log out to refresh it."
      : "The armory updates when the character logs out.";

    var slots = {};
    var gear = $("gear");
    gear.textContent = "";
    data.items.forEach(function (it) {
      slots[it.slot] = it;
      var li = document.createElement("li");
      var slot = document.createElement("span");
      slot.className = "slot";
      slot.textContent = SLOT_NAMES[it.slot] || "Slot " + it.slot;
      var cell = document.createElement("span");
      var a = document.createElement("a");
      a.href = "https://www.wowhead.com/forever/item=" + encodeURIComponent(it.id);
      a.target = "_blank";
      a.rel = "noopener";
      a.textContent = it.name || "Item " + it.id;
      if (QUALITIES.indexOf(it.quality) >= 0) a.className = "q-" + it.quality;
      // Extra details for the Wowhead tooltip: the enchant and the random suffix this copy has.
      var details = [];
      if (it.enchant) details.push("ench=" + Number(it.enchant));
      if (it.suffix >= 10000) details.push("bonus=" + Number(it.suffix));
      else if (it.suffix) details.push("rand=" + Number(it.suffix));
      if (details.length) a.setAttribute("data-wowhead", details.join("&"));
      cell.appendChild(a);
      if (it.enchant) {
        var extra = document.createElement("span");
        extra.className = "extra";
        extra.textContent = " · enchanted";
        cell.appendChild(extra);
      }
      li.appendChild(slot);
      li.appendChild(cell);
      gear.appendChild(li);
    });

    $("code").value = window.BBWL.encode({
      name: data.name, region: data.region, class: data.class, level: data.level, spec: data.spec,
      talents: data.talents, time: data.time, source: "w", slots: slots,
    });
    $("copied").textContent = "";
    result.hidden = false;
    refreshTooltips();
  }

  form.addEventListener("submit", function (event) {
    event.preventDefault();
    var first = $("first").value.trim(), last = $("last").value.trim(), region = $("region").value;
    result.hidden = true;
    if (!first || !last || /\s/.test(first) || /\s/.test(last)) {
      showStatus("Enter the first name and the surname, one word each.", true);
      return;
    }
    if (!workerUrl) {
      showStatus("The lookup service isn't connected yet. Check back soon.", true);
      return;
    }
    go.disabled = true;
    showStatus("Looking up " + first + " " + last + "…");
    var url = workerUrl + "/character?name=" + encodeURIComponent(first + " " + last) + "&region=" + encodeURIComponent(region);
    fetch(url)
      .then(function (res) {
        return res.json().then(function (body) { return { ok: res.ok, body: body }; });
      })
      .then(function (r) {
        if (!r.ok || r.body.error) {
          showStatus(r.body.message || "Lookup failed. Try again in a moment.", true);
          return;
        }
        showStatus("");
        render(r.body);
        try { localStorage.setItem("bbwl-last", JSON.stringify({ first: first, last: last, region: region })); } catch (e) { /* private mode */ }
      })
      .catch(function () {
        showStatus("Couldn't reach the lookup service. Check your connection and try again.", true);
      })
      .then(function () { go.disabled = false; });
  });

  $("copy").addEventListener("click", function () {
    var box = $("code");
    var done = function () { $("copied").textContent = "Copied."; };
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(box.value).then(done, function () { box.select(); });
    } else {
      box.select();
      if (document.execCommand("copy")) done();
    }
  });
  $("code").addEventListener("focus", function () { this.select(); });

  try {
    var last = JSON.parse(localStorage.getItem("bbwl-last") || "null");
    if (last) {
      $("first").value = last.first || "";
      $("last").value = last.last || "";
      if (last.region === "eu" || last.region === "us") $("region").value = last.region;
    }
  } catch (e) { /* ignore */ }
})();
