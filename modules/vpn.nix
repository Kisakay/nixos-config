# VPN WireGuard (toujours actif). Les valeurs sensibles viennent de secrets.nix.
{
  secrets,
  ...
}:

{
  networking.wg-quick.interfaces = {
    # Sortie Internet : tout le trafic passe par vps2 (voir aussi killswitch.nix).
    wg-vps2 = {
      inherit (secrets.wgVps2) address dns privateKeyFile;
      mtu = 1420;

      peers = [
        {
          inherit (secrets.wgVps2)
            publicKey
            presharedKeyFile
            endpoint
            allowedIPs
            ;
          persistentKeepalive = 25;
        }
      ];
    };

    # Réseau de la maison par le VPS : marche aussi quand elle est en 4G.
    wg-home = {
      inherit (secrets.wgHome) address privateKeyFile;
      # Encapsulé dans wg-vps2 (1420) : il faut retirer les 80 octets d'en-tête.
      mtu = 1340;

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
    "interface-name:wg-vps2"
  ];
}
