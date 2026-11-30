{ centerFocusedColumn ? "on-overflow", defaultColumnWidth ? 0.75 }:
let
  workspaceNames = [ "1st" "2nd" "3rd" "4th" "5th" "6th" "7th" "8th" "9th" "10th" ];
  workspaceLabels = import ../home/desktop/workspace-labels.nix;
in
# Render host settings and workspace labels before Home Manager writes the config.
builtins.replaceStrings
  ((map builtins.toJSON workspaceNames) ++ [ "@centerFocusedColumn@" "@defaultColumnWidth@" ])
  ((map builtins.toJSON workspaceLabels) ++ [ (builtins.toJSON centerFocusedColumn) (builtins.toJSON defaultColumnWidth) ])
  (builtins.readFile ./config.kdl)
