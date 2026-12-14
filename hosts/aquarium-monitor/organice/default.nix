# Organice (org-mode in the browser) for second-brain, tailnet-only.
# aquarium-monitor is the hub: no GitHub involved.
#
#   ilum ──ssh (git-shell)──> organice@aquarium-monitor:second-brain.git   (bare hub)
#                                   │ post-receive + 1-min timer
#                                   ▼
#   phone ──https──> tailscale serve :443 ──> nginx 127.0.0.1:8790
#                      /      organice static build
#                      /dav   hacdias/webdav 127.0.0.1:6065 → /var/lib/organice/second-brain/org
#
# The work tree's edits (from the phone) are committed and pushed to the hub every
# minute; pushes from ilum are pulled into the work tree right away by the hook.
#
# On ilum (once):
#   git -C ~/Projects/second-brain remote rename origin github
#   git -C ~/Projects/second-brain remote add origin organice@aquarium-monitor:second-brain.git
#   git -C ~/Projects/second-brain push -u origin main
# After that `SPC n b g` (second-brain-sync) syncs with this box.
#
# In Organice: WebDAV, URL https://aquarium-monitor.tailb9a1a1.ts.net/dav,
# user/password from `sops -d secrets/organice.yaml` or /run/secrets/organice/webdav-env.
#
# GitHub as a third backup (later): push the hub to GitHub from a timer here, or
# `git push github` from ilum.
{ config, lib, pkgs, ... }:

let
  host = "aquarium-monitor.tailb9a1a1.ts.net";
  stateDir = "/var/lib/organice";
  hub = "${stateDir}/second-brain.git";
  checkout = "${stateDir}/second-brain";
  branch = "main";
  nginxPort = 8790;
  webdavPort = 6065;

  # Keys allowed to push/pull the hub (git-shell only).
  clientKeys = [
    # ilum
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDMKjskCaxOZEOZA8bArNPw0Wx8ZfmBHbBuYiRUfCVVJcDbD5qeLHul2ksrWF1SF8MoeY2LUQo7/4FichwEF+IOZmU4VjrwEr0m95ysyGux427csDEI1CRb208FkRwCVmvaXYBUoOm2KlL/aV2QEhFZ6SdtpVK2RAem2ZO5fpMUeNb2hGcIEu0ApYnhQxaOrQFoYGValEBeq9Rr3EKqDuTJC1U+TLQyldMXyTWEa/6vwf85x7wz7aRlZWBi6ubGHuMzWbDNdKQkv1EVsaAwNL83SF3OKwH+5syTG73LEFxq5aZXWsnGo2oeQBI8vepxxi1e+oRAqGY+J/HSgDhfol7SffxNNrY7ywxGBfy4UDJjY41iCRWqlRIOcqkJKHBmyab9JUGDJ/u5vMRJVPSg+WEH32s8KaLZuvH3ku1CXLpgQoPo1fMjT3L6/xvQ9IpTc/RO2SQVtCZd2Rx3r1bmwApX+byds25wCPGydWtF2Iy4EDOZec9etsQxYf1HdeA1l2m6DstJJgk29cfPm15t7gOeX4qGla0BYGDLmykyoc1Vxly6mxDbvRaWGD6pYnkEzy4ibpgm8QC56eTHQVMo8O2S5QBRqhQxYhADb6mzy4K58NdkIbNPD3Mqg2Uau4hivr5Yfa3hwBvpQDuvkHEoIbNLpo9Ex33ll1NER+226xg+uQ== porebski@grandperspective.de"
  ];

  organice = pkgs.callPackage ./package.nix {
    webdavUrl = "https://${host}/dav";
  };

  # Commit work-tree edits, rebase onto the hub, push back. Serialised with flock so the
  # timer and the post-receive hook never run at once.
  sync = pkgs.writeShellApplication {
    name = "organice-sync";
    runtimeInputs = [ pkgs.git pkgs.coreutils pkgs.util-linux ];
    text = ''
      # Called from a hook: drop GIT_DIR & co. that point at the hub.
      # shellcheck disable=SC2046
      unset $(git rev-parse --local-env-vars)

      exec 9>"${stateDir}/sync.lock"
      flock 9

      if [ ! -d "${checkout}/.git" ]; then
        if ! git --git-dir="${hub}" rev-parse -q --verify "refs/heads/${branch}" >/dev/null; then
          echo "organice-sync: hub is empty, waiting for the first push from ilum"
          exit 0
        fi
        git clone -q --branch "${branch}" "${hub}" "${checkout}"
        git -C "${checkout}" config user.name "Organice (aquarium-monitor)"
        git -C "${checkout}" config user.email "organice@aquarium-monitor"
      fi

      cd "${checkout}"
      git add -A org
      if ! git diff --cached --quiet; then
        git commit -q -m "Sync from organice $(date '+%Y-%m-%d %H:%M')"
      fi
      if ! git pull -q --rebase origin "${branch}"; then
        git rebase --abort || true
        echo "organice-sync: conflict between phone edits and the hub; local commit kept in ${checkout}" >&2
        exit 1
      fi
      if [ -n "$(git rev-list "origin/${branch}..HEAD")" ]; then
        # Marks this push as ours so the hub's post-receive hook doesn't re-enter
        # (it would wait forever on the lock we hold).
        ORGANICE_SYNC_PUSH=1 git push -q origin "HEAD:${branch}"
      fi
    '';
  };

  hooks = pkgs.writeTextDir "post-receive" ''
    #!${pkgs.runtimeShell}
    # Our own push from the work tree: nothing to pull.
    [ -n "''${ORGANICE_SYNC_PUSH:-}" ] && exit 0
    # Bring ilum's push into the work tree the phone sees, now rather than in a minute.
    ${lib.getExe sync} || echo "organice: work tree not updated, see the output above" >&2
  '';
  hooksDir = pkgs.runCommand "organice-hooks" { } ''
    cp -r ${hooks} $out
    chmod +x $out/post-receive
  '';
in
{
  sops.secrets."organice/webdav-env" = {
    sopsFile = ../../../secrets/organice.yaml;
    key = "organice_webdav_env";
    owner = "organice";
    restartUnits = [ "webdav.service" ];
  };

  users.users.organice = {
    isSystemUser = true;
    group = "organice";
    home = stateDir;
    createHome = true;
    shell = "${pkgs.git}/bin/git-shell";
    openssh.authorizedKeys.keys =
      map (k: "no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty ${k}") clientKeys;
  };
  users.groups.organice = { };

  systemd.services.organice-hub-init = {
    description = "Create the second-brain hub repository";
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.git ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "organice";
      Group = "organice";
    };
    script = ''
      if [ ! -d ${hub} ]; then
        git init -q --bare --initial-branch=${branch} ${hub}
      fi
      git --git-dir=${hub} config core.hooksPath ${hooksDir}
    '';
  };

  systemd.services.organice-sync = {
    description = "Commit Organice edits and sync with the second-brain hub";
    requires = [ "organice-hub-init.service" ];
    after = [ "organice-hub-init.service" ];
    serviceConfig = {
      Type = "oneshot";
      User = "organice";
      Group = "organice";
      ExecStart = lib.getExe sync;
    };
  };

  systemd.timers.organice-sync = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
    };
  };

  services.webdav = {
    enable = true;
    user = "organice";
    group = "organice";
    environmentFile = config.sops.secrets."organice/webdav-env".path;
    settings = {
      address = "127.0.0.1";
      port = webdavPort;
      prefix = "/dav";
      behindProxy = true;
      directory = "${checkout}/org";
      permissions = "CRUD";
      users = [{
        username = "{env}ORGANICE_USER";
        password = "{env}ORGANICE_PASSWORD";
      }];
    };
  };

  # Until the first push from ilum there is no work tree: skip (not fail) webdav, and
  # start it once the clone appears.
  systemd.services.webdav.unitConfig.ConditionPathIsDirectory = "${checkout}/org";
  systemd.paths.organice-webdav = {
    wantedBy = [ "multi-user.target" ];
    pathConfig = {
      PathExists = "${checkout}/org";
      Unit = "webdav.service";
    };
  };

  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    virtualHosts.organice = {
      listen = [{ addr = "127.0.0.1"; port = nginxPort; }];
      root = organice;
      locations."/" = {
        tryFiles = "$uri /index.html";
      };
      # Never cache the entry points, or the phone keeps an old build after a deploy.
      locations."= /index.html".extraConfig = ''
        add_header Cache-Control "no-cache";
      '';
      locations."= /service-worker.js".extraConfig = ''
        add_header Cache-Control "no-cache";
      '';
      locations."/dav" = {
        proxyPass = "http://127.0.0.1:${toString webdavPort}";
        extraConfig = ''
          client_max_body_size 0;
          proxy_request_buffering off;
        '';
      };
    };
  };

  # tailscale serve config persists in tailscaled; this replaces whatever owned :443
  # (it used to be hey-layer) without touching other ports.
  systemd.services.organice-tailscale-serve = {
    description = "Expose Organice over Tailscale HTTPS";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    requires = [ "tailscaled.service" "nginx.service" ];
    after = [ "network-online.target" "tailscaled.service" "nginx.service" ];
    path = [ config.services.tailscale.package ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 15;
      TimeoutStartSec = 60;
    };
    script = ''
      tailscale serve --bg --yes --https=443 http://127.0.0.1:${toString nginxPort}
    '';
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 443 ];
}
