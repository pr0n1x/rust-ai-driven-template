# Sharing web pages (agent browser)

- Use the `agent-browser` CLI (installed via cargo) to view or drive web
  pages: `agent-browser open <url>`, then `snapshot` (accessibility tree),
  `screenshot`, `get text|title|url`, `click`, `fill`, …
- **Shared, visible browser with the user** — a window both the user and the
  agent see and control, with logins persisted across sessions:

      env XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-0 DISPLAY=:1 \
          AGENT_BROWSER_HEADED=true \
          AGENT_BROWSER_PROFILE=~/.agent-browser/shared-profile \
          agent-browser --args "--no-sandbox" open <url>

  Subsequent `agent-browser` commands talk to the same running session. The
  user shares a page by opening it in that window (or pasting the URL). The
  same settings live in `envrc/browser.envrc`, so a direnv shell needs no
  prefix at all — but an agent's shell has no direnv, hence the long form.
- **Every command auto-launches the browser** when no session is running,
  `get url` as much as `open` — so a bare `agent-browser` works only while
  someone else's session is alive. Use the full form above to be safe.
- **`--no-sandbox` is needed on Ubuntu 23.10+**, which blocks unprivileged
  user namespaces with AppArmor; Playwright's bundled Chromium ships no
  AppArmor profile, so its zygote dies with "No usable sandbox!" before
  DevTools opens. Launch flags apply only when the daemon *starts* — with a
  session already running, `--args` is ignored with a warning, so
  `agent-browser close` first if the flags must change.
- **HTTPS on the local zones** works once the dev CA is in NSS
  (`just cert-trust-nss`) — Chrome and Firefox read NSS, never the system
  bundle that `just cert-trust` fills.
- **Do not try to CDP-attach to the user's main Chrome.** Chrome ≥ 136
  silently disables `--remote-debugging-port` on the default profile
  directory (anti-hijack); the flag is accepted but no port opens.
  `agent-browser --auto-connect`/`--cdp` only reach a Chrome launched with a
  *custom* `--user-data-dir` plus the flag.
