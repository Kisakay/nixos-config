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
# Turn it off temporarily (Internet then goes out with the box's IP):
#   sudo systemctl stop wg-vpn-watchdog.timer wg-quick-wg-vpn vpn-killswitch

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
in
{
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
