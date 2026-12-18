{pkgs, ...}:

{
  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];

      # Les gros builds Rust (LTO fat) prennent ~9 Go par rustc : sur 16 cœurs
      # sans limite, un build de cosmic-comp a saturé les 31 Go et l'OOM killer
      # a tué Discord. Compilation limitée à 4 cœurs en tout : 1 build à la fois,
      # 4 cœurs chacun, le reste pour la session.
      max-jobs = 1;
      cores = 4;
    };

    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 7d";
    };

    optimise.automatic = true;
  };

  # Si la RAM sature malgré tout, l'OOM killer doit sacrifier un build Nix
  # plutôt que les applis de la session (les builders héritent de ce score).
  systemd.services.nix-daemon.serviceConfig.OOMScoreAdjust = 1000;

  # Pas de swap disque (swapDevices = [ ]) : swap compressé en RAM pour
  # absorber les pics au lieu de déclencher l'OOM killer directement.
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # Réglages pour un swap en zram. Avec les valeurs par défaut, kcompactd
  # saturait un cœur et les allocations bloquaient (allocstall), ce qui fait
  # des à-coups en jeu.
  boot.kernel.sysctl = {
    "vm.swappiness" = 180; # zram est bien plus rapide que relire le disque
    "vm.page-cluster" = 0; # pas de lecture anticipée, inutile en RAM
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125; # kswapd libère plus tôt, en arrière-plan
    "vm.compaction_proactiveness" = 0; # pas de compaction préventive
  };

  environment.systemPackages = with pkgs; [
    nixd
  ];

  nixpkgs.config.allowUnfree = true;
}
