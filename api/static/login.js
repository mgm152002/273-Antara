(() => {
  const state = { mode: "headers", users: [], user: null };
  const style = document.createElement("style");
  style.textContent = `
    .signin-backdrop { position: fixed; inset: 0; z-index: 1000; display: grid; place-items: center; padding: 16px;
      background: color-mix(in srgb, var(--bg) 70%, transparent); backdrop-filter: blur(6px); }
    .signin { width: min(360px, 100%); background: var(--panel); color: var(--ink); border: 1px solid var(--line);
      border-radius: 10px; padding: 22px; box-shadow: 0 12px 40px rgb(0 0 0 / .18); font: 14px/1.5 var(--sans); }
    .signin h2 { margin: 0 0 4px; font-size: 17px; }
    .signin p { margin: 0 0 16px; color: var(--muted); font-size: 13px; }
    .signin label { display: block; margin: 12px 0 4px; font-size: 12px; color: var(--soft); }
    .signin input, .signin select { width: 100%; box-sizing: border-box; padding: 8px 10px; font: inherit; color: var(--ink);
      background: var(--bg); border: 1px solid var(--line); border-radius: 6px; }
    .signin button { margin-top: 18px; width: 100%; padding: 9px; font: inherit; font-weight: 600; cursor: pointer;
      color: var(--accent-ink, #fff); background: var(--accent); border: 0; border-radius: 6px; }
    .signin .error { margin-top: 10px; min-height: 1.5em; color: var(--bad); font-size: 13px; }
    .who-menu { position: relative; }
    .who-native { position: absolute; width: 1px; height: 1px; opacity: 0; pointer-events: none; }
    .who-button { display: inline-flex; align-items: center; gap: 8px; padding: 3px 10px 3px 3px; font: inherit; font-size: 12.5px;
      color: var(--ink); background: var(--panel); border: 1px solid var(--line); border-radius: 999px; cursor: pointer; }
    .who-button:hover { border-color: var(--muted); }
    .who-button::after { content: ""; width: 10px; height: 6px; margin-left: 2px;
      background: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='10' height='6'%3E%3Cpath d='M1 1l4 4 4-4' fill='none' stroke='%2364748b' stroke-width='1.5'/%3E%3C/svg%3E") no-repeat center; }
    .who-button .who-text span { color: var(--muted); }
    .who-face { flex: none; display: grid; place-items: center; width: 24px; height: 24px; border-radius: 50%;
      background: var(--accent-tint); color: var(--accent); font-weight: 600; font-size: 12px; }
    .who-list { position: absolute; right: 0; top: calc(100% + 6px); z-index: 50; min-width: 300px; margin: 0; padding: 6px; list-style: none;
      background: var(--panel); border: 1px solid var(--line); border-radius: 10px; box-shadow: 0 12px 32px rgb(0 0 0 / .16); }
    .who-list li { display: flex; align-items: center; gap: 10px; padding: 8px 10px; border-radius: 7px; cursor: pointer; color: var(--ink); }
    .who-list li:hover, .who-list li:focus-visible { background: var(--hair); outline: none; }
    .who-list li[aria-selected="true"] { background: var(--accent-tint); }
    .who-list .who-face { width: 30px; height: 30px; font-size: 13px; }
    .who-list b { display: block; font-size: 13px; font-weight: 600; }
    .who-list small { display: block; color: var(--muted); font-size: 12px; }
    @media (max-width: 640px) { .who-button .who-text span { display: none; } .who-list { min-width: 260px; } }
  `;
  document.head.append(style);

  function node(tag, attrs = {}, ...children) {
    const element = document.createElement(tag);
    for (const [key, value] of Object.entries(attrs)) element.setAttribute(key, value);
    element.append(...children);
    return element;
  }

  function prompt(message = "Sign in with your demo account.") {
    return new Promise((resolve) => {
      const user = state.users.length
        ? node("select", { id: "signin-user", name: "username", autocomplete: "username" },
            ...state.users.map((name) => node("option", { value: name }, name)))
        : node("input", { id: "signin-user", name: "username", autocomplete: "username", required: "" });
      const password = node("input", { id: "signin-password", name: "password", type: "password", autocomplete: "current-password", required: "" });
      const error = node("div", { class: "error", role: "alert" });
      const form = node("form", { class: "signin" },
        node("h2", {}, "Antara"),
        node("p", {}, message),
        node("label", { for: "signin-user" }, "User"), user,
        node("label", { for: "signin-password" }, "Password"), password,
        node("button", { type: "submit" }, "Sign in"),
        error);
      const backdrop = node("div", { class: "signin-backdrop" }, form);
      form.addEventListener("submit", async (event) => {
        event.preventDefault();
        error.textContent = "";
        const response = await fetch("/auth/login", {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({ username: user.value, password: password.value }),
        });
        if (!response.ok) { error.textContent = "Wrong user or password"; password.select(); return; }
        state.user = await response.json();
        backdrop.remove();
        resolve(state.user);
      });
      document.body.append(backdrop);
      password.focus();
    });
  }

  function readCookie(name) {
    const match = document.cookie.match(new RegExp(`(?:^|; )${name}=([^;]*)`));
    return match ? decodeURIComponent(match[1]) : "";
  }

  const capital = (text) => text.charAt(0).toUpperCase() + text.slice(1);

  function menu(select) {
    const wrap = node("div", { class: "who-menu" });
    select.before(wrap);
    select.classList.add("who-native");
    select.tabIndex = -1;
    select.setAttribute("aria-hidden", "true");
    const button = node("button", { type: "button", class: "who-button", "aria-haspopup": "listbox", "aria-expanded": "false" });
    const list = node("ul", { class: "who-list", role: "listbox", hidden: "" });
    const options = [...select.options];
    const person = (option) => capital(option.value.split("|")[0]);
    const face = (option) => node("span", { class: "who-face", "aria-hidden": "true" }, person(option).charAt(0));
    const items = options.map((option) => {
      const item = node("li", { role: "option", tabindex: "-1" }, face(option),
        node("span", { class: "who-text" }, node("b", {}, option.dataset.role), node("small", {}, `${person(option)} · ${option.dataset.can}`)));
      item.addEventListener("click", () => choose(option));
      return item;
    });
    list.append(...items);
    wrap.append(select, button, list);

    function paint() {
      const option = select.selectedOptions[0] || options[0];
      button.replaceChildren(face(option), node("span", { class: "who-text" }, node("b", {}, option.dataset.role), node("span", {}, ` · ${person(option)}`)));
      button.setAttribute("aria-label", `Signed in as ${person(option)}, ${option.dataset.role}. Change user`);
      items.forEach((item, index) => item.setAttribute("aria-selected", String(options[index] === option)));
    }
    function close() {
      list.hidden = true;
      button.setAttribute("aria-expanded", "false");
    }
    function open() {
      list.hidden = false;
      button.setAttribute("aria-expanded", "true");
      (items[select.selectedIndex] || items[0]).focus();
    }
    function choose(option) {
      close();
      button.focus();
      if (select.value === option.value) return;
      select.value = option.value;
      select.dispatchEvent(new Event("change"));
    }

    button.addEventListener("click", () => (list.hidden ? open() : close()));
    button.addEventListener("keydown", (event) => {
      if (event.key === "ArrowDown") { event.preventDefault(); open(); }
    });
    list.addEventListener("keydown", (event) => {
      const index = items.indexOf(document.activeElement);
      if (event.key === "ArrowDown") items[(index + 1) % items.length].focus();
      else if (event.key === "ArrowUp") items[(index - 1 + items.length) % items.length].focus();
      else if (event.key === "Enter" || event.key === " ") choose(options[index]);
      else if (event.key === "Escape") { close(); button.focus(); }
      else if (event.key === "Tab") close();
      else return;
      event.preventDefault();
    });
    document.addEventListener("click", (event) => { if (!wrap.contains(event.target)) close(); });
    select.addEventListener("change", paint);
    paint();
    return wrap;
  }

  window.antaraSession = {
    menu,
    remember(select, name) {
      const saved = readCookie(name);
      if ([...select.options].some((option) => option.value === saved)) select.value = saved;
      select.addEventListener("change", () => {
        document.cookie = `${name}=${encodeURIComponent(select.value)}; path=/; max-age=43200; SameSite=Lax`;
      });
    },
  };

  window.antaraLogin = {
    mode: () => state.mode,
    user: () => state.user,
    async start(config) {
      state.mode = config.mode;
      state.users = config.users || [];
      if (state.mode !== "password") return null;
      const response = await fetch("/auth/me");
      state.user = response.ok ? await response.json() : await prompt();
      return state.user;
    },
    prompt,
    async signOut() {
      await fetch("/auth/logout", { method: "POST" });
      location.reload();
    },
  };
})();

(() => {
  const KEY = "antara.theme";
  const MODES = ["system", "light", "dark"];
  const LABELS = { system: "System", light: "Light", dark: "Dark" };
  const ICONS = {
    system: "M8 2a6 6 0 1 0 0 12A6 6 0 0 0 8 2zm0 0v12",
    light: "M8 5a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM8 1v1.5M8 13.5V15M1 8h1.5M13.5 8H15M3 3l1 1M12 12l1 1M3 13l1-1M12 4l1-1",
    dark: "M13 9.5A5.5 5.5 0 0 1 6.5 3 5.5 5.5 0 1 0 13 9.5z",
  };
  const style = document.createElement("style");
  style.textContent = `
    .theme-toggle { display: inline-flex; align-items: center; gap: 6px; height: 30px; padding: 0 10px; flex: none;
      border: 1px solid var(--line); border-radius: 999px; background: var(--panel); color: var(--soft);
      font: 500 12.5px/1 var(--sans); cursor: pointer; white-space: nowrap; }
    .theme-toggle:hover { color: var(--ink); border-color: var(--muted); }
    .theme-toggle svg { flex: none; }
    @media (max-width: 640px) { .theme-toggle .theme-label { display: none; } .theme-toggle { padding: 0 8px; } }
  `;
  document.head.append(style);

  function saved() {
    try {
      const mode = localStorage.getItem(KEY);
      return MODES.includes(mode) ? mode : "system";
    } catch (_) { return "system"; }
  }

  function apply(mode) {
    if (mode === "system") delete document.documentElement.dataset.theme;
    else document.documentElement.dataset.theme = mode;
    try {
      if (mode === "system") localStorage.removeItem(KEY); else localStorage.setItem(KEY, mode);
    } catch (_) {}
  }

  function paint(button, mode) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", "0 0 16 16");
    svg.setAttribute("width", "14");
    svg.setAttribute("height", "14");
    svg.setAttribute("aria-hidden", "true");
    const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
    path.setAttribute("d", ICONS[mode]);
    path.setAttribute("fill", "none");
    path.setAttribute("stroke", "currentColor");
    path.setAttribute("stroke-width", "1.5");
    path.setAttribute("stroke-linecap", "round");
    svg.append(path);
    const label = document.createElement("span");
    label.className = "theme-label";
    label.textContent = LABELS[mode];
    button.replaceChildren(svg, label);
    const next = MODES[(MODES.indexOf(mode) + 1) % MODES.length];
    button.title = `Theme: ${LABELS[mode]}. Switch to ${LABELS[next]}`;
    button.setAttribute("aria-label", button.title);
  }

  const button = document.createElement("button");
  button.type = "button";
  button.className = "theme-toggle";
  let mode = saved();
  apply(mode);
  paint(button, mode);
  button.addEventListener("click", () => {
    mode = MODES[(MODES.indexOf(mode) + 1) % MODES.length];
    apply(mode);
    paint(button, mode);
  });
  window.addEventListener("storage", (event) => {
    if (event.key !== KEY) return;
    mode = saved();
    apply(mode);
    paint(button, mode);
  });
  const anchor = document.getElementById("account") || document.getElementById("who");
  if (anchor) anchor.before(button);
})();

window.antaraPages = (fallback) => {
  const pages = [...document.querySelectorAll(".page[data-page]")];
  const links = [...document.querySelectorAll(".side-nav a[data-page]")];
  let shown = null;
  function show() {
    const wanted = decodeURIComponent(location.hash.slice(1));
    const target = pages.find((page) => page.dataset.page === wanted && !page.dataset.off) ? wanted : fallback;
    for (const page of pages) page.hidden = page.dataset.page !== target;
    for (const link of links) {
      const here = link.pathname === location.pathname && link.dataset.page === target;
      link.classList.toggle("current", here);
      if (here) link.setAttribute("aria-current", "page"); else link.removeAttribute("aria-current");
    }
    if (shown && shown !== target) window.scrollTo(0, 0);
    shown = target;
    const page = pages.find((item) => item.dataset.page === target);
    const title = page?.querySelector(".page-head h1")?.textContent;
    if (title) document.title = `Antara · ${title}`;
  }
  window.addEventListener("hashchange", show);
  show();
  return { show };
};
