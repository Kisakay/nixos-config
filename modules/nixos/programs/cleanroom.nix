{ pkgs, lib, ... }:

let
  # Cleanroom (anciennement PhotoClair) : galerie et tri local de photos (dépôt git@192.168.10.1:k/cleanroom.git).
  # Le binaire est compilé hors du système (cargo build --release dans le dépôt, puis copié dans
  # ~/.local/share/cleanroom) : une mise à jour de Cleanroom ne demande pas de reconstruire le système.
  binary = "/home/kisakay/.local/share/cleanroom/cleanroom";

  # Bibliothèques chargées à l'exécution par l'interface egui (OpenGL, Wayland, X11, clavier).
  runtimeLibs = with pkgs; [
    libGL
    libxkbcommon
    wayland
    libx11
    libxcursor
    libxi
    libxrandr
  ];

  cleanroom = pkgs.writeShellScriptBin "cleanroom" ''
    if [ ! -x ${binary} ]; then
      echo "Cleanroom n'est pas installé (${binary} introuvable)." >&2
      exit 0  # pas d'échec : le démarrage de session ne doit pas relancer en boucle
    fi
    export LD_LIBRARY_PATH=${lib.makeLibraryPath runtimeLibs}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    # Lancé par systemd au démarrage de session, avec un PATH minimal : on y remet celui de la session
    # (xdg-open pour ouvrir photos et vidéos dans leur appli, fusermount3 pour les coffres chiffrés).
    export PATH="$PATH:/run/wrappers/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:${pkgs.xdg-utils}/bin:${pkgs.ffmpeg}/bin"
    export MALLOC_ARENA_MAX="''${MALLOC_ARENA_MAX:-2}"
    exec ${binary} "$@"
  '';

  # Serveur Cleanroom (cleanroomd) : même principe, compilé dans le dépôt puis copié dans
  # ~/.local/share/cleanroom/server avec le tableau de bord web (dossier web). Il sert la bibliothèque
  # de l'appli (clé "library" de ~/.cleanroom.json) sur cette machine et sur le VPN wg-home.
  serverDir = "/home/kisakay/.local/share/cleanroom/server";

  cleanroomd = pkgs.writeShellScriptBin "cleanroomd-session" ''
    if [ ! -x ${serverDir}/cleanroomd ]; then
      echo "Le serveur Cleanroom n'est pas installé (${serverDir}/cleanroomd introuvable)." >&2
      exit 0
    fi
    library=$(${pkgs.jq}/bin/jq -r '.library // empty' "$HOME/.cleanroom.json" 2>/dev/null)
    if [ -z "$library" ] || [ ! -d "$library" ]; then
      echo "Aucune bibliothèque Cleanroom configurée (~/.cleanroom.json)." >&2
      exit 0
    fi
    # Lancé par systemd au démarrage de session, avec un PATH minimal : on y remet celui de la session
    # (xdg-open pour ouvrir photos et vidéos dans leur appli, fusermount3 pour les coffres chiffrés).
    export PATH="$PATH:/run/wrappers/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:${pkgs.xdg-utils}/bin:${pkgs.ffmpeg}/bin"
    export MALLOC_ARENA_MAX="''${MALLOC_ARENA_MAX:-2}"
    # Tableau de bord local en HTTP sur 127.0.0.1:18750 ; HTTPS (certificat auto-signé, épinglé par l'appli
    # Android) sur l'adresse wg-home 10.8.0.10:18751, pour le téléphone et les appareils du VPN. Si wg-home
    # n'est pas encore monté au démarrage, le serveur réessaie cette adresse tout seul.
    exec ${serverDir}/cleanroomd --library "$library" --bind 127.0.0.1:18750 --web ${serverDir}/web \
      --tls-self-signed --tls-name 10.8.0.10 --tls-bind 10.8.0.10:18751
  '';

  desktopItem = pkgs.makeDesktopItem {
    name = "cleanroom";
    desktopName = "Cleanroom";
    comment = "Visionner, dédupliquer et classer les photos";
    exec = "cleanroom";
    icon = "folder-pictures";
    categories = [
      "Graphics"
      "Utility"
    ];
  };
in
{
  # Démarrage à l'ouverture de session : voir session-autostart.nix.
  environment.systemPackages = [
    cleanroom
    cleanroomd
    desktopItem
  ];

  # Le serveur démarre avec la session utilisateur (tableau de bord sur http://127.0.0.1:18750).
  systemd.user.services.cleanroom-server = {
    description = "Cleanroom server (local web dashboard)";
    wantedBy = [ "default.target" ];
    after = [ "network.target" ];
    serviceConfig = {
      ExecStart = "${cleanroomd}/bin/cleanroomd-session";
      Restart = "on-failure";
      RestartSec = 5;
      # Les tâches (indexation, visages) tournent en arrière-plan sans gêner l'usage du PC.
      Nice = 10;
    };
  };
}
