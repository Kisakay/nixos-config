{ pkgs, ... }:

# Login screen, apps and services around the niri session (niri.nix).
# The COSMIC desktop is gone, its apps stay.

{
  # Login screen; its wallpaper and colours follow Noctalia ([shell.greeter_sync]).
  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordlessSyncUsers = [ "kisa" ];
    cursorTheme = {
      package = pkgs.bibata-cursors;
      name = "Bibata-Modern-Classic";
    };
    settings = {
      session.default = "Niri";
      user.default = "kisa";
      cursor.size = 24;
      keyboard = {
        layout = "us";
        variant = "alt-intl";
      };
      # Same scale as rice/niri/config.kdl.
      output.scales = "eDP-1:1.25";
      # Screen off after two minutes: by default it stays on until the battery dies.
      idle.timeout = 120;
    };
  };

  # Lid closed: suspend, also on the charger; keep going with an external screen.
  # Noctalia locks before suspending. After a wake-up logind ignores the lid for
  # HoldoffTimeoutSec: 30 s by default, too long when it is closed again quickly.
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
    HoldoffTimeoutSec = "10s";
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
    cosmic-wallpapers # default wallpaper in rice/noctalia/config.toml

    loupe # image viewer
    # Video player: uosc interface, thumbnails on the seek bar, media keys.
    (mpv.override {
      scripts = with mpvScripts; [
        uosc
        thumbfast
        mpris
      ];
    })

    snapshot # camera
    gnome-sound-recorder

    adw-gtk3 # GTK theme set by COSMIC
    adwaita-icon-theme
    hicolor-icon-theme
    pop-icon-theme
    alsa-utils
    glib
    networkmanagerapplet # nm-connection-editor
    playerctl
    pulseaudio # pactl
    xdg-user-dirs

    pciutils # lspci, used by Sodium to identify the graphics card
  ];

  environment.pathsToLink = [
    "/share/backgrounds"
    "/share/cosmic"
    "/share/icons"
  ];

  # What the COSMIC module used to turn on.
  security.polkit.enable = true;
  hardware.bluetooth.enable = true;
  services = {
    accounts-daemon.enable = true;
    acpid.enable = true;
    avahi.enable = true;
    geoclue2.enable = true;
    gnome.gnome-keyring.enable = true;
    gvfs.enable = true;
    libinput.enable = true;
    # Power modes in the bar and the control center.
    power-profiles-daemon.enable = true;
    switcherooControl.enable = true;
    system76-scheduler.enable = true;
    upower.enable = true;
  };
  xdg.sounds.enable = true;
  qt = {
    enable = true;
    platformTheme = "qt5ct";
  };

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

  # Console keyboard; the session's is in rice/niri/config.kdl.
  services.xserver.xkb = {
    layout = "us";
    variant = "alt-intl";
  };
  console.useXkbConfig = true;

  # Nerd Font.
  fonts.packages = with pkgs; [
    fira
    nerd-fonts.jetbrains-mono
    noto-fonts
    open-sans
  ];

  # Binaires précompilés (JDK téléchargé par les launchers Minecraft, etc.).
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      # AWT du JDK (ImageIO, utilisé par Xaero's World Map).
      libx11
      libxext
      libxi
      libxrender
      libxtst

      # Fenêtrage et rendu.
      libxcb
      libxcursor
      libxrandr
      libxxf86vm
      libxkbcommon
      wayland
      libGL
      vulkan-loader

      # Audio.
      alsa-lib
      libpulseaudio
      openal

      # Divers.
      flite # Narrateur de Minecraft.
      fontconfig
      freetype
      udev
      zlib
    ];
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nix.settings.auto-optimise-store = true;
}
