{ pkgs, inputs, ... }:

let
  # Electron picks the keyring from the desktop's name and does not know niri:
  # without this flag it cannot decrypt the app's database key, and Signal
  # refuses to open its (intact) database.
  withKeyring =
    exe: pkg:
    pkgs.symlinkJoin {
      name = "${exe}-keyring";
      paths = [ pkg ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram "$out/bin/${exe}" --add-flags --password-store=gnome-libsecret
      '';
    };
in
{
  # Overlay plein écran façon ShadowPlay (Alt+Z), au lieu de l'ancienne UI GTK
  programs.gpu-screen-recorder = {
    enable = true;
    ui.enable = true;
  };

  environment.systemPackages = with pkgs; [
    thunderbird
    telegram-desktop
    (withKeyring "signal-desktop" signal-desktop)
    (withKeyring "element-desktop" element-desktop)
    session-desktop

    # mumble

    # anydesk
    remmina
    # rustdesk
    freerdp

    filezilla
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
