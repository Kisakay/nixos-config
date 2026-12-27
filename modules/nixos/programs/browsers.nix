{ inputs, pkgs, ... }:

{
  programs.firefox.enable = true;

  environment.systemPackages = [
    inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
  ]
  ++ (with pkgs; [
    # Chromium does not know niri: point it to the keyring its cookies use.
    (chromium.override { commandLineArgs = "--password-store=gnome-libsecret"; })
    tor-browser
  ]);
}
