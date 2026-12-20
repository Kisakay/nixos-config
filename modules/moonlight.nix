{ pkgs, ... }:

# Moonlight : client de streaming vers Sunshine sur le PC (host « computer »).
#
# Le PC est joint par le VPN maison : dans Moonlight, ajouter l’hôte à la main
# avec 10.8.0.10 (mDNS ne traverse pas WireGuard), puis entrer le PIN affiché
# dans l’interface de Sunshine (https://10.8.0.10:47990, onglet « PIN »).
#
# Décodage matériel via VA-API (intel-media-driver, voir hardware.nix).
# Aucun port à ouvrir : le flux répond aux connexions ouvertes par Moonlight.

{
  environment.systemPackages = with pkgs; [
    moonlight-qt
  ];
}
