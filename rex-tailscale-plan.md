# Plan: reach ilum's Rex server over Tailscale (from Windows Emacs/rexel)

Status (2026-12-08): ilum side done (steps 1–3). Windows side (steps 4–6) pending.

## Goal

Use the Rex server on **ilum** from Emacs on the Windows machine (**pp-pc**),
through rexel, without installing anything new on Windows and without running
a second Emacs on ilum:

- terminals: Windows Emacs → rexel → HTTPS/WebSocket over Tailscale → Rex on ilum
- files: Windows Emacs → TRAMP (`/ssh:ilum:`) → ilum

## Done on ilum

1. `hosts/ilum/home/default.nix` has `services.rex.tailscale = { enable = true;
   hostname = "rex-ilum"; }` (ilum only; `rex.nix` is shared by every host).
   Applied with `make home-switch`. **Not committed yet.**
2. `rex.service` restarted and the embedded tsnet node enrolled.
   `rex server status` → `tailscale: running · rex-ilum.tailb9a1a1.ts.net`.
   `loginctl enable-linger` is on, so the server outlives a logout.
3. Verified from ilum:
   - `tailscale status` lists `rex-ilum` (100.79.42.93, owner `przempore@`).
   - `rex -S rex-ilum.tailb9a1a1.ts.net ls` lists the same sessions as `rex ls`.
   - `curl https://rex-ilum.tailb9a1a1.ts.net/` → TLS verifies (Tailscale-issued
     public cert), HTTP 404 on `/` (expected; the API is under `/api/...`).

Still to do on ilum:
- In the Tailscale admin console, disable key expiry for `rex-ilum`.
- Optional: make linger declarative, `users.users.przemek.linger = true;` in
  ilum's NixOS config, so a reinstall doesn't lose it.

## Does `lisp/rexel-windows.el` need changes? No.

Checked against the rexel source (pin `da3f456`):

- rexel dials https endpoints itself: `rexel--open-network` uses
  `open-network-stream … :type 'tls`, then websocket.el for the handshake.
  No Unix socket and no relay are involved.
- All four advices in `rexel-windows.el` act only on `npipe:////./pipe/…`
  endpoints and pass everything else to the original function.
  `my/rexel-windows-hosts` only prepends the local pipe server to the list
  that `rexel--hosts` returns, and that list still includes `rexel-hosts` and
  `rex hosts list`.
- `rexel--connect` skips its "socket exists" check for http(s) endpoints.

So the Windows host list becomes "this machine" (local named pipe) + "ilum"
(https over the tailnet), and you pick one at the `Rex host:` prompt.

Don't use an `ssh://` host on Windows: rexel forwards a **Unix socket** over
ssh for those, and Windows Emacs can't dial it.

## Step 4: doom-config: register the host (separate repo, `~/Projects/doom-config`)

The repo is up to date with `origin/main` (95b740d, same rev nixos-config pins).

In `config.el`, in the `use-package! rexel` `:config` block, next to the
existing `windows-nt` branch:

```elisp
  (when (eq system-type 'windows-nt)
    (load! "lisp/rexel-windows")
    ;; ilum's server over Tailscale; the label matches the ssh/TRAMP host
    ;; name so rexel picks it in /ssh:ilum: directories.
    (setq rexel-hosts '(("ilum" . "rex-ilum.tailb9a1a1.ts.net"))))
```

Windows only: on ilum the local socket is already the same server, and a
second "ilum" entry would make rexel reach itself over the tailnet.

Alternative without a config change: on Windows run
`rex hosts add ilum rex-ilum.tailb9a1a1.ts.net`. rexel reads `rex hosts list`
too, and `rex -S ilum ls` then also works from a Windows shell. The
`rexel-hosts` version is tracked in git, so prefer it.

Also add two lines to README.md's Windows section: the host is reached
natively over https (no relay), and Tailscale on pp-pc must be running.

Optional, both platforms: evil-ghostel binds `C-c C-r` in block buffers
(`evil-ghostel-toggle-send-escape`), which shadows `rexel-prefix-key`, so the
rexel prefix map (new tab, split, close, detach, sync-layout) is unreachable.
Either set `rexel-prefix-key` to a free key, or bind `rexel-prefix-map` under
the leader, e.g. `SPC o r b`.

## Step 5: Windows (pp-pc) prerequisites and checks

1. Start Tailscale on pp-pc (it was last seen 48 days ago) with the same account
   (`przempore@`). Rex only lets in the account that enrolled `rex-ilum`.
   `tailscale status` should list `rex-ilum`.
2. Name and TLS from a Windows shell:
   `curl.exe -sS -o NUL -w "%{http_code}\n" https://rex-ilum.tailb9a1a1.ts.net/`
   should print `404`.
3. In Emacs: `M-: (gnutls-available-p)` should be non-nil. Without GnuTLS,
   https endpoints can't work.
4. `git pull` the dotfiles and `git submodule update --remote emacs/doom`
   (or whatever brings doom-config to the new commit), then restart Emacs.
5. Check that Windows' rexel is new enough. Doom on Windows doesn't use the Nix
   pin. `C-h v rexel-hosts` should mention `"studio.tail1234.ts.net"` / https
   endpoints. If it doesn't, `doom upgrade` or pin rexel to `da3f456`.

## Step 6: Use it

- **Attach:** `SPC o r a`, then `Rex host: ilum`, then pick the session.
  `rexel-attach-display` is `focused`, so it shows the active tab's focused
  block. Use `SPC u SPC o r a` to choose a block or tab instead.
- **New session on ilum:** `SPC o r n`, then pick `ilum`. The shell starts in
  ilum's home, since a local Windows directory means nothing there.
- **Switch tabs:** each tab is a buffer `*rex:<session>:<n>*` (`SPC b b`), or
  `SPC u <n> SPC o r r` for tab n, or `SPC u M-x rexel-sync-layout` to pick a tab
  and lay out its splits.
- **Detach:** `SPC o r d`. Sessions keep running on ilum.
- **Debug:** `*Messages*` (`rexel: connecting to ilum...`), and from a Windows
  shell `rex -S rex-ilum.tailb9a1a1.ts.net ls` to separate network problems from
  rexel problems.

## Step 7 (optional): TRAMP + terminals in one Emacs

1. `ssh ilum` from Windows without a prompt (key in ssh-agent, host key known).
   MagicDNS name: `ilum.tailb9a1a1.ts.net` (Tailscale SSH is off on ilum).
2. Open `/ssh:ilum:~/Projects/<project>/` in Windows Emacs.
3. `SPC o r p` (rexel-project) should then use the server **labelled `ilum`**,
   which is the https host from step 4. The label matching the TRAMP host name
   is what makes this work. Block buffers keep `default-directory` under
   `/ssh:ilum:`, so `find-file` from a terminal opens ilum's files.
4. If Windows TRAMP needs `plink`:
   `(setq rexel-tramp-hosts '(("ilum" . "/plink:przemek@ilum:")))`

## Fallbacks

- Windows Terminal, then `ssh ilum`, then `rex-attach` (installed on ilum by
  `rex.nix`; prefix `Ctrl-A`).
- `ssh -t ilum emacsclient -t`: Emacs on ilum, local socket, no Tailscale needed.

## Rollback

- Remove `services.rex.tailscale` from ilum, `make home-switch`,
  `systemctl --user restart rex.service`, `rex server tailscale logout` (or
  delete `rex-ilum` in the admin console).
- Remove the `rexel-hosts` line from doom-config.
