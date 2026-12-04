{ inputs, pkgs, ... }:
{
  imports = [ inputs.rex.homeManagerModules.default ];

  # A personal server shared by Rexel in Emacs and rex-attach in any terminal.
  services.rex.enable = true;
  # SSH configuration is managed separately in the private Home Manager module.
  programs.rex.sshGuard = false;

  home.packages = [
    inputs.rex-attach.packages.${pkgs.stdenv.hostPlatform.system}.rex-attach
  ];
}
