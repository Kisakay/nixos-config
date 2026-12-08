# VPN WireGuard (toujours actif). Les valeurs sensibles viennent de secrets.nix.
{
  secrets,
  ...
}:

{
  networking.wg-quick.interfaces = {
    # Réseau de la maison par le VPS : marche aussi quand elle est en 4G.
    wg-home = {
      inherit (secrets.wgHome) address privateKeyFile;
      mtu = 1420;

      peers = [
        {
          inherit (secrets.wgHome)
            publicKey
            presharedKeyFile
            endpoint
            allowedIPs
            ;
          persistentKeepalive = 25;
        }
      ];
    };
  };

  networking.networkmanager.unmanaged = [
    "interface-name:wg-home"
  ];
}
