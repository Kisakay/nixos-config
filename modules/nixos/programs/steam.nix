{ pkgs, ... }:

let
  System = import ../../../hosts/computer/username.nix;
in
{
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
  };

  programs.gamescope.enable = true;

  # À activer par jeu, dans les options de lancement Steam :
  #   gamemoderun %command%
  programs.gamemode = {
    enable = true;
    settings = {
      general = {
        desiredgov = "performance";
        # La priorité des processus reste gérée par system76-scheduler.
        renice = 0;
      };
      # Garde la RX 7600 (card1) à ses fréquences hautes pendant le jeu : en
      # "auto" elle redescend dès que le CPU limite, d'où des à-coups.
      # Revient à "auto" à la fermeture du jeu.
      gpu = {
        apply_gpu_optimisations = "accept-responsibility";
        gpu_device = 1;
        amd_performance_level = "high";
      };
    };
  };

  # Les règles polkit de gamemode (gouverneur, GPU) visent ce groupe.
  users.users.${System.Username}.extraGroups = [ "gamemode" ];

  # Synchronisation NT dans le noyau, utilisée par Proton si /dev/ntsync existe.
  boot.kernelModules = [ "ntsync" ];

  environment.systemPackages = [ pkgs.mangohud ];
}
