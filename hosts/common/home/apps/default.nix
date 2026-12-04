{ lib, enableGhostty ? true, enableGui ? true, ... }:
{
  imports = [
    # ./firefox.nix
    ./direnv.nix
    ./emacs
    ./fish.nix
    ./git.nix
    ./hansard
    ./herdr.nix
    ./kitty
    ./mpv.nix
    ./nvim
    ./packages.nix
    ./ranger.nix
    ./rex.nix
    ./starship.nix
    ./superfile.nix
    ./tmux.nix
    ./wezterm
    ./zathura.nix
    ./zen
    ./zsh.nix
  ] ++ lib.optionals enableGui [
    ./discord.nix
    ./gui-packages.nix
  ] ++ lib.optionals enableGhostty [
    ./ghostty.nix
  ];
}
