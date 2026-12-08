{ inputs, lib, pkgs, ... }:
let
  # rex-attach's default terminal shortcuts, keyed by what follows the prefix.
  prefixBindings = {
    "ctrl+shift+'" = "pane.split.down";
    "ctrl+shift+5" = "pane.split.right";
    "\"" = "pane.split.down";
    "%" = "pane.split.right";
    "o" = "pane.focus_next";
    "c" = "client.tab.new";
    "n" = "client.tab.next";
    "p" = "client.tab.previous";
    "d" = "client.detach";
    "?" = "client.shortcuts";
  };
  withPrefix = prefix: f:
    lib.mapAttrs' (key: action: lib.nameValuePair "${prefix}>${key}" (f action)) prefixBindings;
in
{
  imports = [ inputs.rex.homeManagerModules.default ];

  # A personal server shared by Rexel in Emacs and rex-attach in any terminal.
  services.rex.enable = true;
  # SSH configuration is managed separately in the private Home Manager module.
  programs.rex.sshGuard = false;

  home.packages = [
    inputs.rex-attach.packages.${pkgs.stdenv.hostPlatform.system}.rex-attach
  ];

  # Overrides merge onto rex-attach's defaults, so unbind the Ctrl-B prefix
  # (null) and rebind the same actions under Ctrl-A.
  xdg.configFile."rex-attach/config.json".text = builtins.toJSON {
    shortcuts.terminal =
      withPrefix "ctrl+b" (_: null)
      // { "ctrl+b>ctrl+b" = null; }
      // withPrefix "ctrl+a" lib.id
      // { "ctrl+a>ctrl+a" = "client.send_prefix"; };
  };
}
