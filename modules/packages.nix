# Paquets installés dans le profil système.
{ inputs, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # Utilitaires système
    vim
    wget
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
    libreoffice-qt-stable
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
    python313Packages.grammalecte
    nss
    ntfs3g
    unrar
    p7zip
    xlsx2csv

    # Utils
    acpi
    windterm
    cisco-packet-tracer_9 # désactivé : requiert un .deb manuel (nix-store --add-fixed) et casse le build après flake update
    tree
    # Logiciel d'édition de texte
    # onlyoffice-desktopeditors
    sushi
    cosmic-viewer
    cosmic-ext-calculator

    kdePackages.kdeconnect-kde
    kdePackages.filelight

    prismlauncher
    php
    gnome-disk-utility

    signal-desktop

    claude-code
    claude-code-router
  ];
}
