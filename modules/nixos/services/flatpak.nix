{ pkgs, ... }:

let
  # Flatpak supprime les clés X-Cosmic*/X-HostWaylandDisplay… des .desktop
  # exportés : sans X-CosmicApplet=true, COSMIC ne liste pas les applets
  # installées en Flatpak. Ce script corrige les .desktop directement dans
  # ~/.local/share/flatpak/exports : cosmic-panel ne lance un applet comme
  # Flatpak (socket Wayland héritée) que si son .desktop est sous ce dossier.
  fixCosmicApplets = pkgs.writeShellApplication {
    name = "flatpak-cosmic-applets";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.diffutils
    ];
    text = builtins.readFile ../scripts/flatpak-cosmic-applets.sh;
  };
in
{
  services.flatpak.enable = true;

  # À l'ouverture de session...
  systemd.user.services.flatpak-cosmic-applets = {
    description = "Restore X-Cosmic keys on Flatpak COSMIC applets";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${fixCosmicApplets}/bin/flatpak-cosmic-applets";
    };
  };

  # ...et à chaque installation, mise à jour ou suppression d'un Flatpak.
  systemd.user.paths.flatpak-cosmic-applets = {
    description = "Watch Flatpak exported desktop entries";
    wantedBy = [ "default.target" ];
    pathConfig = {
      PathChanged = [
        "%h/.local/share/flatpak/exports/share/applications"
      ];
      Unit = "flatpak-cosmic-applets.service";
    };
  };
}
