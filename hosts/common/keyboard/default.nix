{ ... }:
{
  services.xserver.xkb = {
    layout = "real-prog-dvorak";
    extraLayouts.real-prog-dvorak = {
      description = "Real proogrammer dvorak";
      languages = [ "pl" ];
      symbolsFile = ./symbols/real-prog-dvorak.xkb;
    };
  };

  console.useXkbConfig = true;

  # HHKB Hybrid over USB: swap only left Alt/Super; keep right Alt for Polish.
  # Leave the keyboard's hardware Alt/Super swap disabled.
  services.udev.extraHwdb = ''
    evdev:input:b0003v04FEp0021*
     KEYBOARD_KEY_700e2=leftmeta
     KEYBOARD_KEY_700e3=leftalt
  '';
}
