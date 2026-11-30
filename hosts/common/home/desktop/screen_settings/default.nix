{ pkgs, ... }:
{
  home.packages = with pkgs; [
    feh
    imv
  ];

  xdg.mimeApps.defaultApplications = {
    "image/jpeg" = [ "imv.desktop" ];
    "image/png" = [ "imv.desktop" ];
  };

  home.file.".background-image" = {
    source = ./wallpaper/nature_of_fear_Nicola_Samori.jpg;
    # source = ./wallpaper;
  };
}
