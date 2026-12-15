{ pkgs, ... }:

# Internet VPN "wg-vpn" with a kill switch.
#
# - Every IPv4/IPv6 packet goes through wg-vpn (wg-quick: table + fwmark 51820,
#   with the main table only used for non-default routes: LAN, wg-home, wg2).
# - Kill switch: the nftables table `inet vpn_killswitch` is loaded before the
#   network comes up. Nothing may leave through a physical interface (br0,
#   enp4s0, or any future Wi-Fi / USB / 4G NIC) except to the LAN, or
#   WireGuard transport packets carrying the fwmark. If wg-vpn is down,
#   Internet is cut instead of going out with the box's IP.
# - The other tunnels keep working on their own: wg-home (wireguard.nix) and
#   the NetworkManager "nc" connection (wg2) use the same fwmark, so they reach
#   their endpoint directly and do not depend on wg-vpn.
# - Watchdog: restarts wg-vpn when it is down or its last handshake is older
#   than 3 minutes. The kill switch stays in place during the restart.
#
# Endpoint and keys stay out of this public repo: /etc/wg0.nix (`vpn`) and
# the key files it points to.
#
# Turn it off temporarily (Internet then goes out with the box's IP), with the `vpn`
# command (the same as on fw12):
#   vpn pause          15 minutes, then everything comes back by itself
#   vpn pause 1h       any duration (a bare number = minutes; 0 = until `vpn reprise`)
#   vpn reprise        everything back now
#   vpn statut         current state
# A reboot always brings everything back.

let
  vpn = (import /etc/wg0.nix).vpn;

  # 51820: what wg-quick picks for its table and fwmark with Table = auto.
  fwmark = "0xca6c";

  # Interfaces that never reach the Internet directly.
  localIfaces = [
    "lo"
    "wg*" # wg-vpn, wg-home, wg2 (NetworkManager "nc")
    "tun*"
    "virbr*" # libvirt NAT network
    "vnet*" # libvirt VM taps
    "podman*"
    "docker*"
    "veth*"
  ];

  allowLocal = builtins.concatStringsSep "\n" (
    map (i: ''    oifname "${i}" accept'') localIfaces
  );

  rules = pkgs.writeText "vpn-killswitch.nft" ''
    table inet vpn_killswitch
    delete table inet vpn_killswitch

    table inet vpn_killswitch {
      set lan4 {
        type ipv4_addr
        flags interval
        elements = { 192.168.2.0/24, 169.254.0.0/16, 224.0.0.0/4, 255.255.255.255 }
      }

      set lan6 {
        type ipv6_addr
        flags interval
        elements = { fe80::/10, fc00::/7, ff00::/8 }
      }

      # Traffic about to leave through a physical interface.
      chain wan {
        meta mark ${fwmark} accept
        ip daddr @lan4 accept
        ip6 daddr @lan6 accept
        icmpv6 type { nd-router-solicit, nd-neighbor-solicit, nd-neighbor-advert } accept
        counter reject with icmpx type admin-prohibited
      }

      chain output {
        type filter hook output priority filter; policy accept;
    ${allowLocal}
        jump wan
      }

      chain forward {
        type filter hook forward priority filter; policy accept;
        # VMs bridged on br0 are LAN hosts of their own.
        iifname "br0" oifname "br0" accept
    ${allowLocal}
        jump wan
      }
    }
  '';

  nft = "${pkgs.nftables}/bin/nft";

  # `vpn`: pause and resume wg-vpn, its kill switch and its watchdog (from fw12's killswitch.nix).
  vpnCli = pkgs.writeShellApplication {
    name = "vpn";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      gnused
      nftables
      systemd
      wireguard-tools
    ];
    text = ''
      usage() {
        cat <<'EOF'
      usage : vpn pause [durée]   met le VPN et le killswitch en pause (défaut : 15 min)
                                  ex. 30, 30min, 1h ; 0 = jusqu'à « vpn reprise »
              vpn reprise         réactive le killswitch, puis le VPN et sa surveillance
              vpn statut          affiche l'état
      EOF
      }

      cmd="''${1:-statut}"
      case "$cmd" in
        -h | --help | help) usage; exit 0 ;;
      esac

      # Everything below touches the firewall: root only.
      if [ "$(id -u)" -ne 0 ]; then
        exec sudo "$(readlink -f "$0")" "$@"
      fi

      self="$(readlink -f "$0")"
      timer=vpn-reprise

      killswitch_actif() { nft list table inet vpn_killswitch >/dev/null 2>&1; }

      annuler_minuteur() {
        systemctl stop "$timer.timer" 2>/dev/null || true
        systemctl reset-failed "$timer.timer" "$timer.service" 2>/dev/null || true
      }

      pause() {
        duree="''${1:-15min}"
        if [[ "$duree" =~ ^[0-9]+$ ]] && [ "$duree" != 0 ]; then duree="''${duree}min"; fi

        annuler_minuteur
        # The resume timer is set before anything opens: if it fails, nothing opens.
        if [ "$duree" != 0 ]; then
          if ! systemd-analyze timespan "$duree" >/dev/null 2>&1; then
            echo "durée invalide : $duree" >&2
            exit 1
          fi
          systemd-run --quiet --unit="$timer" --on-active="$duree" \
            --timer-property=AccuracySec=1s "$self" reprise
        fi

        # The watchdog first, or it would bring wg-vpn back within 30 seconds.
        systemctl stop wg-vpn-watchdog.timer
        systemctl stop wg-quick-wg-vpn
        systemctl stop vpn-killswitch
        if killswitch_actif; then nft delete table inet vpn_killswitch; fi

        if [ "$duree" = 0 ]; then
          echo "VPN + killswitch en pause, sans limite : « vpn reprise » pour réactiver."
        else
          echo "VPN + killswitch en pause pour $duree (reprise automatique)."
        fi
      }

      reprise() {
        annuler_minuteur
        # The kill switch first: no moment where traffic leaves in the clear once wg-vpn is back.
        systemctl reload-or-restart vpn-killswitch
        systemctl start wg-quick-wg-vpn
        systemctl start wg-vpn-watchdog.timer
        echo "VPN + killswitch réactivés."
      }

      statut() {
        if killswitch_actif; then echo "killswitch : actif"; else echo "killswitch : EN PAUSE"; fi
        if systemctl is-active --quiet wg-quick-wg-vpn; then
          last=$(wg show wg-vpn latest-handshakes 2>/dev/null | awk '{print $2}')
          if [ -n "$last" ] && [ "$last" != 0 ]; then
            echo "VPN wg-vpn : actif (dernier échange il y a $(( $(date +%s) - last )) s)"
          else
            echo "VPN wg-vpn : actif (pas encore d'échange)"
          fi
        else
          echo "VPN wg-vpn : ARRÊTÉ"
        fi
        if systemctl is-active --quiet wg-vpn-watchdog.timer; then
          echo "surveillance : active"
        else
          echo "surveillance : EN PAUSE"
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
  environment.systemPackages = [ vpnCli ];

  networking.wg-quick.interfaces.wg-vpn = {
    address = vpn.address;
    privateKeyFile = vpn.privateKeyFile;
    mtu = 1420;

    peers = [
      {
        inherit (vpn) publicKey presharedKeyFile endpoint;
        allowedIPs = [
          "0.0.0.0/0"
          "::/0"
        ];
        persistentKeepalive = 25;
      }
    ];
  };

  # Leaves the default route alone and keeps wg-quick's policy routing.
  networking.networkmanager.unmanaged = [ "interface-name:wg-vpn" ];

  # Same fwmark as wg-vpn: wg-home's UDP goes straight to the VPS.
  networking.wireguard.interfaces.wg-home.fwMark = fwmark;

  systemd.services.vpn-killswitch = {
    description = "VPN kill switch (no Internet outside wg-vpn)";
    wantedBy = [ "sysinit.target" ];
    wants = [ "network-pre.target" ];
    before = [ "network-pre.target" ];
    after = [ "systemd-modules-load.service" ];
    unitConfig.DefaultDependencies = false;

    # The rules file replaces the table in one transaction: reloading never
    # leaves a gap, stopping would.
    reloadIfChanged = true;

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${nft} -f ${rules}";
      ExecReload = "${nft} -f ${rules}";
      ExecStop = "${nft} delete table inet vpn_killswitch";
    };
  };

  systemd.services.wg-vpn-watchdog = {
    description = "Restart wg-vpn when its tunnel is dead";
    path = [
      pkgs.wireguard-tools
      pkgs.systemd
      pkgs.coreutils
      pkgs.gawk
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      unit=wg-quick-wg-vpn.service

      if ! systemctl is-active --quiet "$unit"; then
        echo "wg-vpn is down, starting it"
        systemctl start "$unit" || true
        exit 0
      fi

      now=$(date +%s)
      up=$(systemctl show -P ActiveEnterTimestamp --timestamp=unix "$unit" | tr -d @)
      # Leave a fresh tunnel time to do its first handshake.
      if [ -n "$up" ] && [ $((now - up)) -lt 90 ]; then
        exit 0
      fi

      last=$(wg show wg-vpn latest-handshakes | awk '{print $2}')
      if [ -z "$last" ] || [ $((now - ''${last:-0})) -gt 180 ]; then
        echo "wg-vpn: last handshake $((now - ''${last:-0}))s ago, restarting"
        systemctl restart "$unit" || true
      fi
    '';
  };

  systemd.timers.wg-vpn-watchdog = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "30s";
      AccuracySec = "5s";
    };
  };
}
