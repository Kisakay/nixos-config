{ pkgs, ... }:

let
  vpn = import /etc/wg0.nix;
in
{

  networking.nat.enable = true;

  networking.wireguard = {
    interfaces.wg-home = {
      ips = vpn.home.ips;
      mtu = 1420;
      privateKeyFile = vpn.home.privateKeyFile;

      peers = [
        {
          inherit (vpn.home)
            publicKey
            presharedKeyFile
            allowedIPs
            endpoint
            ;
          persistentKeepalive = 25;
        }
      ];
    };
  };
}
