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
    # Sort en direct, sans passer par wg-vps2 (latence de Moonlight) : même
    # fwmark que lui (51820, choisi par wg-quick) pour éviter sa route par
    # défaut. killswitch.nix autorise ce seul flux.
    wg-home = {
      inherit (secrets.wgHome) address privateKeyFile;
      mtu = 1420;
      extraOptions.FwMark = "0xca6c";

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
