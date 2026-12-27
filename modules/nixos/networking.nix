{ pkgs, ... }:

let
  # The firewall below is off and br0 has public IPv6 addresses (no NAT): refuse
  # new IPv6 connections coming from the Internet, whatever the router does.
  # IPv4, local IPv6 (fe80, fc00::/7), the VPNs and replies are not affected.
  # A LAN device using its own public IPv6 is refused too: it must use IPv4.
  ipv6Guard = pkgs.writeText "ipv6-guard.nft" ''
    table inet ipv6_guard
    delete table inet ipv6_guard

    table inet ipv6_guard {
      chain input {
        type filter hook input priority filter; policy accept;
        iifname != "br0" accept
        meta nfproto != ipv6 accept
        ct state established,related accept
        # Neighbour discovery, router adverts, path MTU.
        meta l4proto ipv6-icmp accept
        ip6 saddr { fe80::/10, fc00::/7 } accept
        counter drop
      }
    }
  '';

  nft = "${pkgs.nftables}/bin/nft";
in
{
  systemd.services.ipv6-guard = {
    description = "Refuse IPv6 connections coming from the Internet";
    wantedBy = [ "sysinit.target" ];
    wants = [ "network-pre.target" ];
    before = [ "network-pre.target" ];
    after = [ "systemd-modules-load.service" ];
    unitConfig.DefaultDependencies = false;
    reloadIfChanged = true;

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${nft} -f ${ipv6Guard}";
      ExecReload = "${nft} -f ${ipv6Guard}";
      ExecStop = "${nft} delete table inet ipv6_guard";
    };
  };

  networking.networkmanager = {
    enable = true;
    plugins = [ pkgs.networkmanager-openvpn ];

    # DNS comes from networking.nameservers only, never from a DHCP lease.
    dns = "none";

    # wg-home est géré par systemd-networkd/wireguard-tools (natif NixOS),
    # PAS par NetworkManager : sinon NM peut le down au bout d'un moment.
    # enp4s0 + br0 sont gérés en natif NixOS pour le bridge libvirt,
    # PAS par NetworkManager : sinon conflit entre les deux.
    unmanaged = [
      "interface-name:wg-home"
      "interface-name:enp4s0"
      "interface-name:br0"
    ];
  };

  # NetworkManager does not manage br0, so it reports "local only" and GNOME
  # apps believe they are offline: let them read the routes from the kernel.
  environment.sessionVariables.GIO_USE_NETWORK_MONITOR = "netlink";

  # Bridge natif pour les VMs libvirt (enp4s0 esclave, IP statique sur br0).
  # NetworkManager ne touche ni enp4s0 ni br0 (voir unmanaged ci-dessus).
  networking = {
    useDHCP = false;
    bridges."br0".interfaces = [ "enp4s0" ];
    interfaces."enp4s0".useDHCP = false;
    interfaces."br0" = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = "192.168.2.200";
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = "192.168.2.1";
    # Public resolvers, reached through wg-vpn (services/vpn.nix): asking the
    # box would send every DNS query out with its IP.
    nameservers = [
      "8.8.8.8"
      "8.8.4.4"
      "2001:4860:4860::8888"
      "2001:4860:4860::8844"
    ];
    domain = "lan";
  };

  # B550M AORUS ELITE : pas de Wi-Fi ni Bluetooth embarqués,
  # pas de rfkill à forcer (no-op sur tour).
  hardware.bluetooth.enable = false;

  environment.systemPackages = [
    pkgs.util-linux
  ];

  networking.firewall = {
    enable = false;
    allowPing = true;

    allowedTCPPorts = [
      22
      80
      443
      3000
      3001
      3871
      4560
      8000
      25565
      11434
      51105
    ];
    allowedUDPPorts = [
      53
      51820
      51105
    ];

    trustedInterfaces = [
      "virbr0"
      "br0"
    ];
  };

  services.openssh = {
    enable = true;

    ports = [
      22
    ];

    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
      KbdInteractiveAuthentication = false;
      ChallengeResponseAuthentication = false;

      # SSH forwarding
      AllowTcpForwarding = "yes";
      AllowAgentForwarding = "yes";
      X11Forwarding = false;
      GatewayPorts = "no";
    };
  };
}
