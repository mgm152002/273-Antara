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

  window.antaraSession = {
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
