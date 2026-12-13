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
    export PATH="$PATH:${pkgs.ffmpeg}/bin"
    export MALLOC_ARENA_MAX="''${MALLOC_ARENA_MAX:-2}"
    exec ${binary} "$@"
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
    desktopItem
  ];
}
