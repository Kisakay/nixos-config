# Killswitch : rien ne part vers Internet hors du tunnel wg-vps2.
# Le réseau local (imprimante, NAS, SSH...) reste joignable en direct.
#
# Liste blanche d'interfaces : toute carte inconnue (Wi-Fi, Ethernet, partage USB...)
# est bloquée d'office. Indépendant de wg-quick : si le tunnel tombe, tout reste bloqué.
# Le hook postrouting couvre à la fois la machine, Docker et les VM.
#
# Portail captif (Wi-Fi public), pour ouvrir temporairement :
#   sudo systemctl stop wg-quick-wg-vps2 && sudo nft delete table inet killswitch
# puis refermer :
#   sudo systemctl reload killswitch && sudo systemctl start wg-quick-wg-vps2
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

  # Un seul fichier = une seule transaction : aucun instant sans protection au rechargement.
  rules = pkgs.writeText "killswitch.nft" ''
    table inet killswitch
    delete table inet killswitch

    table inet killswitch {
      chain postrouting {
        type filter hook postrouting priority 300; policy drop;

        oifname "lo" accept
        oifname "wg-vps2" accept

        # Réseaux internes à la machine ; wg-home ressort lui-même par wg-vps2.
        oifname "wg-home" accept
        oifname "virbr*" accept
        oifname "docker0" accept
        oifname "br-*" accept

        # Le strict nécessaire pour monter le tunnel : le tunnel lui-même et le DHCP.
        ip daddr ${endpointIp} udp dport ${endpointPort} accept
        meta nfproto ipv4 udp sport 68 udp dport 67 accept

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
in
{
  environment.systemPackages = [ pkgs.nftables ];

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
