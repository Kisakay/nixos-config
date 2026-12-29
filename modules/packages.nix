# Paquets installés dans le profil système.
{ inputs, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # Utilitaires système
    vim
    wget
    curl
    jq
    unzip
    zip
    killall
    htop
    btop
    gitFull
    direnv
    remmina

    steam
    # Nix Inteligience
    nixfmt
    nil
    sshfs
    nixd

    # Shell et terminal
    zsh
    windterm
    fastfetch
    onefetch
    ffmpeg
    file

    telegram-desktop

    # Applications
    vlc
    thunderbird
    tor-browser
    krita

    inputs.discord-phoenix.packages.${pkgs.system}.default

    # dorion
    wine

    # BTS SIO
    libreoffice
    vscodium
    hunspellDicts.fr-moderne # Dictionnaire français moderne
    gimp
    xournalpp
    libinput

    nmap

    kdePackages.kolourpaint
    zed-editor

    # Bibliothèques et outils
    sqlite
    # python313Packages.grammalecte # désactivé : metadata check KO
    nss
    ntfs3g
    unrar
    p7zip
    xlsx2csv

    # Utils
    acpi
    windterm
    tree
    # Logiciel d'édition de texte
    # onlyoffice-desktopeditors
    sushi
    cosmic-ext-calculator

    kdePackages.kdeconnect-kde
    kdePackages.filelight

    prismlauncher
    php
    gnome-disk-utility

    # Electron picks the keyring from the desktop's name and does not know niri:
    # without this flag Signal cannot decrypt its (intact) database.
    (symlinkJoin {
      name = "signal-desktop-keyring";
      paths = [ signal-desktop ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram "$out/bin/signal-desktop" --add-flags --password-store=gnome-libsecret
      '';
    })

    claude-code
    claude-code-router
  ];
}
