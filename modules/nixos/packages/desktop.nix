{ pkgs, inputs, ... }:

{
  # Overlay plein écran façon ShadowPlay (Alt+Z), au lieu de l'ancienne UI GTK
  programs.gpu-screen-recorder = {
    enable = true;
    ui.enable = true;
  };

  environment.systemPackages = with pkgs; [
    thunderbird
    telegram-desktop
    signal-desktop
    element-desktop
    session-desktop

    # mumble

    # anydesk
    remmina
    # rustdesk
    freerdp

    filezilla
    deluge-gtk
    wine

    prismlauncher
    lunar-client
    # Natif plutôt que Flatpak : Rich Presence Discord sans relais IPC.
    dolphin-emu

    networkmanagerapplet
    kdePackages.kolourpaint
    kdePackages.filelight
    gnome-disk-utility
    desktop-file-utils

    inputs.tidaLuna.packages.${stdenv.hostPlatform.system}.default

    discordchatexporter-desktop
  ];
}
