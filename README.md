# nixos-config

Configuration NixOS flake-based pour une **tour desktop** (Ryzen 7 5700X, RX 7600 XT, B550), session niri + Noctalia, avec les applications COSMIC (fichiers, terminal, lecteur, visionneuse).

## Utilisation

```bash
# Appliquer la config
sudo nixos-rebuild switch --flake /etc/nixos#computer

# Mettre à jour les inputs
nix flake update

# Formater le code
nix fmt
```

## Session niri

`Super+F1` (ou le clavier dans la barre) affiche tous les raccourcis, avec recherche. Les réglages se rechargent à la sauvegarde, sans rebuild :

- `rice/niri/config.kdl` : écrans, raccourcis, règles de fenêtres
- `rice/noctalia/config.toml` : barre, dock, lanceur, thème (la fenêtre de réglages de Noctalia passe devant)
- `rice/noctalia/plugins/shortcuts` : la fenêtre des raccourcis, remplie depuis `config.kdl`
- `rice/noctalia/plugins/tasks` : la todo Google Tasks à côté de l'horloge (synchro : `modules/nixos/scripts/google-tasks.py`)
- `rice/niri/mimeapps.list` : applications par défaut sous niri
- `modules/nixos/desktop/session.nix` : écran de connexion, applications COSMIC, trousseau et services
- `modules/nixos/desktop/niri.nix` : paquets, plugins Noctalia figés, luminosité des écrans externes
- `modules/nixos/scripts/niri-session.py` : rouvre au login les applications de la dernière session, à leur place

## Notes

- Le firewall est **activé** avec une allowlist explicite (TCP : 22, 80, 443, 3000, 3001, 3871, 4560, 8000, 25565 — UDP : 53, 51820). Ajouter les ports nécessaires dans `modules/nixos/networking.nix`.
- Le GC nix tourne chaque semaine et supprime les générations de plus de 30 jours (`modules/nixos/nix.nix`).
- Les paquets sont dédupliqués et regroupés par thème ; chaque module porte sa logique (ex. OBS côté programmes, noyau côté boot).
