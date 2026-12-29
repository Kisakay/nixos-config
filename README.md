# Configuration NixOS — machine « framework-laptop-12 »

Arborescence :

```
.
├── flake.nix                    # Entrée du flake (inputs + nixosConfigurations.fw12)
├── flake.lock
├── hosts/
│   └── framework-laptop-12/
│       ├── default.nix          # Point d'entrée de la machine « framework-laptop-12 »
│       └── hardware-configuration.nix  # Généré par nixos-generate-config
├── rice/                        # Réglages du bureau, rechargés à la sauvegarde, sans rebuild
│   ├── cosmic/                  # Réglages et thème des applis COSMIC
│   ├── niri/                    # Écran, clavier, tactile, raccourcis (Super+F1)
│   └── noctalia/                # Barre, dock, lanceur, verrouillage, plugins
└── modules/
    ├── default.nix              # Agrège les modules ci-dessous
    ├── boot.nix                 # Bootloader, noyau, LUKS
    ├── desktop.nix              # Écran de connexion, applis et services du bureau
    ├── flake-packages.nix       # QxChat, Zen Browser (inputs du flake)
    ├── hardware.nix             # Impression
    ├── locale.nix               # Fuseau horaire, i18n
    ├── network.nix              # Réseau, pare-feu
    ├── niri.nix                 # Session niri + Noctalia, Google Tasks, réouverture des applis
    ├── nix.nix                  # Nix / nixpkgs
    ├── packages.nix             # Paquets système
    ├── programs.nix             # Firefox, shell
    ├── ssh.nix                  # SSH (serveur + client)
    ├── tablet.nix               # Mode tablette : clavier à l'écran, rotation, gestes
    ├── users.nix                # Utilisateurs
    └── vpn.nix                  # VPN WireGuard
```

## Reconstruire

```sh
sudo nixos-rebuild switch --impure --flake /etc/nixos#fw12
```

> `nixos-generate-config` régénère `configuration.nix` et `hardware-configuration.nix`
> à la racine de `/etc/nixos` : en cas de réexécution, replacer le résultat dans
> `hosts/framework-laptop-12/`.
