# Calculatrice NumWorks : accès USB sans root (WebUSB, mise à jour, mode DFU).
# On n'utilise pas services.udev.extraRules : il génère 99-local.rules, lu après
# 73-seat-late.rules, donc trop tard pour que le tag "uaccess" soit pris en compte.
{ pkgs, ... }:

{
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "numworks-udev-rules";
      destination = "/lib/udev/rules.d/70-numworks.rules";
      text = ''
        SUBSYSTEM=="usb", ATTR{idVendor}=="0483", ATTR{idProduct}=="a291", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="0483", ATTR{idProduct}=="df11", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="0483", ATTR{idProduct}=="a51a", TAG+="uaccess"
      '';
    })
  ];
}
