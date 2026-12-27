{ pkgs, ... }:

# Login screen, apps and services around the niri session (niri.nix).
# The COSMIC desktop is gone, its apps stay.

let
  System = import ../../../hosts/computer/username.nix;
in
{
  # Login screen; its wallpaper and colours follow Noctalia ([shell.greeter_sync]).
  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordlessSyncUsers = [ System.Username ];
    cursorTheme = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Classic";
    };
    settings = {
      session.default = "Niri";
      user.default = System.Username;
      cursor.size = 24;
      keyboard = {
        layout = "us";
        variant = "alt-intl";
      };
      # Same layout as rice/niri/config.kdl.
      output = {
        layout = "DP-2:0,0; HDMI-A-1:2560,0";
        transforms = "HDMI-A-1:90";
        scales = "DP-2:1; HDMI-A-1:1";
      };
    };
  };

  environment.systemPackages = with pkgs; [
    cosmic-edit
    cosmic-files
    cosmic-monitor
    cosmic-player
    cosmic-reader
    cosmic-store
    cosmic-term
    cosmic-viewer
    cosmic-icons

    adw-gtk3 # GTK theme set by COSMIC
    adwaita-icon-theme
    hicolor-icon-theme
    pop-icon-theme
    alsa-utils
    glib
    playerctl
    xdg-user-dirs
  ];

  environment.pathsToLink = [
    "/share/cosmic"
    "/share/icons"
  ];

  # What the COSMIC module used to turn on.
  security.polkit.enable = true;
  security.rtkit.enable = true;
  services = {
    accounts-daemon.enable = true;
    acpid.enable = true;
    avahi.enable = true;
    geoclue2.enable = true;
    gnome.gnome-keyring.enable = true;
    gvfs.enable = true;
    libinput.enable = true;
    switcherooControl.enable = true;
    system76-scheduler.enable = true;
    upower.enable = true;
  };
  xdg.sounds.enable = true;
  qt = {
    enable = true;
    platformTheme = "qt5ct";
  };
  fonts.packages = with pkgs; [
    fira
    open-sans
  ];

  programs.seahorse.enable = true;
  programs.dconf.enable = true;

  xdg.portal = {
    enable = true;
    xdgOpenUsePortal = false;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = "*";
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };
}
