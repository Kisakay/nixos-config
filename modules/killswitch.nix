# Killswitch : rien ne part vers Internet hors du tunnel wg-vps2, sauf le
# transport chiffré de wg-home vers le VPS de la maison (voir vpn.nix).
# Le réseau local (imprimante, NAS, SSH...) reste joignable en direct.
#
# Liste blanche d'interfaces : toute carte inconnue (Wi-Fi, Ethernet, partage USB...)
# est bloquée d'office. Indépendant de wg-quick : si le tunnel tombe, tout reste bloqué.
# Le hook postrouting couvre à la fois la machine, Docker et les VM.
#
# Portail captif (Wi-Fi public) : la commande `vpn` met VPN + killswitch en pause.
#   vpn pause          pause de 15 min, puis reprise automatique
#   vpn pause 1h       durée au choix (un nombre seul = minutes ; 0 = sans limite)
#   vpn reprise        tout réactiver tout de suite
#   vpn statut         état actuel
# Un redémarrage réactive toujours tout.
{
  lib,
  pkgs,
  secrets,
  ...
}:

let
  endpoint = lib.splitString ":" secrets.wgVps2.endpoint;
  endpointIp = lib.elemAt endpoint 0;
  endpointPort = lib.elemAt endpoint 1;

  homeEndpoint = lib.splitString ":" secrets.wgHome.endpoint;
  homeIp = lib.elemAt homeEndpoint 0;
  homePort = lib.elemAt homeEndpoint 1;

  # Un seul fichier = une seule transaction : aucun instant sans protection au rechargement.
  rules = pkgs.writeText "killswitch.nft" ''
    table inet killswitch
    delete table inet killswitch

    table inet killswitch {
      chain postrouting {
        type filter hook postrouting priority 300; policy drop;

        oifname "lo" accept
        oifname "wg-vps2" accept

        # Réseaux internes à la machine ; le transport de wg-home est autorisé plus bas.
        oifname "wg-home" accept
        oifname "virbr*" accept
        oifname "docker0" accept
        oifname "br-*" accept

        # Le strict nécessaire pour monter le tunnel : le tunnel lui-même et le DHCP.
        ip daddr ${endpointIp} udp dport ${endpointPort} accept
        meta nfproto ipv4 udp sport 68 udp dport 67 accept

        # Transport de wg-home : direct vers le VPS de la maison, paquets marqués seulement.
        meta mark 0xca6c ip daddr ${homeIp} udp dport ${homePort} accept

        # Réseau local. Le DNS y est bloqué : la box relaierait les requêtes hors du VPN.
        # Plages privées seulement, pour qu'un Wi-Fi hostile ne puisse pas faire passer
        # des adresses publiques pour du local (routes poussées par DHCP).
        meta l4proto { tcp, udp } th dport { 53, 853 } counter drop comment "DNS hors VPN"
        ip daddr {
          10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16,
          224.0.0.0/24, 239.255.255.250, 255.255.255.255
        } accept
        ip6 daddr { fe80::/10, fc00::/7, ff02::/16 } accept

        counter comment "bloqué"
      }
    }
  '';

  load = "${pkgs.nftables}/bin/nft -f ${rules}";

  vpn = pkgs.writeShellApplication {
    name = "vpn";
    runtimeInputs = with pkgs; [
      coreutils
      gnused
      nftables
      systemd
    ];
    text = ''
      usage() {
        cat <<'EOF'
      usage : vpn pause [durée]   met le VPN et le killswitch en pause (défaut : 15 min)
                                  ex. 30, 30min, 1h ; 0 = jusqu'à « vpn reprise »
              vpn reprise         réactive le killswitch puis le VPN
              vpn statut          affiche l'état
      EOF
      }

      cmd="''${1:-statut}"
      case "$cmd" in
        -h | --help | help) usage; exit 0 ;;
      esac

      # Tout ce qui suit touche au pare-feu : il faut être root.
      if [ "$(id -u)" -ne 0 ]; then
        exec sudo "$(readlink -f "$0")" "$@"
      fi

      self="$(readlink -f "$0")"
      timer=vpn-reprise

      killswitch_actif() { nft list table inet killswitch >/dev/null 2>&1; }

      annuler_minuteur() {
        systemctl stop "$timer.timer" 2>/dev/null || true
        systemctl reset-failed "$timer.timer" "$timer.service" 2>/dev/null || true
      }

      pause() {
        duree="''${1:-15min}"
        if [[ "$duree" =~ ^[0-9]+$ ]] && [ "$duree" != 0 ]; then duree="''${duree}min"; fi

        annuler_minuteur
        # Le minuteur est posé avant d'ouvrir quoi que ce soit : s'il échoue, rien ne s'ouvre.
        if [ "$duree" != 0 ]; then
          if ! systemd-analyze timespan "$duree" >/dev/null 2>&1; then
            echo "durée invalide : $duree" >&2
            exit 1
          fi
          systemd-run --quiet --unit="$timer" --on-active="$duree" \
            --timer-property=AccuracySec=1s "$self" reprise
        fi

        systemctl stop wg-quick-wg-vps2
        if killswitch_actif; then nft delete table inet killswitch; fi

        if [ "$duree" = 0 ]; then
          echo "VPN + killswitch en pause, sans limite : « vpn reprise » pour réactiver."
        else
          echo "VPN + killswitch en pause pour $duree (reprise automatique)."
        fi
      }

      reprise() {
        annuler_minuteur
        # Le killswitch d'abord : aucun instant où le trafic sort en clair une fois le VPN relancé.
        systemctl reload-or-restart killswitch
        systemctl start wg-quick-wg-vps2
        echo "VPN + killswitch réactivés."
      }

      statut() {
        if killswitch_actif; then echo "killswitch : actif"; else echo "killswitch : EN PAUSE"; fi
        if systemctl is-active --quiet wg-quick-wg-vps2; then
          echo "VPN wg-vps2 : actif"
        else
          echo "VPN wg-vps2 : ARRÊTÉ"
        fi
        if systemctl is-active --quiet "$timer.timer"; then
          echo "reprise automatique :"
          systemctl list-timers --no-pager "$timer.timer" | sed -n 2p
        fi
      }

      case "$cmd" in
        pause | off) pause "''${2:-}" ;;
        reprise | resume | on) reprise ;;
        statut | status) statut ;;
        *) usage >&2; exit 1 ;;
      esac
    '';
  };
in
{
  environment.systemPackages = [
    pkgs.nftables
    vpn
  ];

  systemd.services.killswitch = {
    description = "Killswitch VPN (wg-vps2)";
    wantedBy = [ "sysinit.target" ];
    wants = [ "network-pre.target" ];
    before = [
      "network-pre.target"
      "NetworkManager.service"
      "shutdown.target"
    ];
    after = [ "systemd-modules-load.service" ];
    conflicts = [ "shutdown.target" ];
    # Si le killswitch ne se charge pas, pas de réseau du tout.
    requiredBy = [ "NetworkManager.service" ];
    unitConfig.DefaultDependencies = false;

    reloadIfChanged = true;
    # Pas d'ExecStop, volontairement : arrêter le service n'ouvre rien.
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = load;
      ExecReload = load;
    };
  };
}
