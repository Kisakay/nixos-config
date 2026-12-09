# SSH : serveur (connexions entrantes) et raccourcis du client.
{ lib, ... }:

let
  # Le réseau de la maison passe par le VPN wg-home (modules/vpn.nix).
  hosts = {
    # Maison
    "h0" = {
      HostName = "192.168.10.254"; # routeur
      User = "anais";
    };
    "h1 h" = {
      HostName = "192.168.10.1";
      User = "anais";
    };
    "h2" = {
      HostName = "192.168.10.2";
      User = "kisakay";
    };
    "pc" = {
      HostName = "10.8.0.10";
      User = "kisakay";
    };

    # Extérieur
    "h3" = {
      HostName = "51.255.166.135"; # VPS
      User = "debian";
    };
    "nc" = {
      HostName = "nc.ihorizon.org";
      User = "root";
    };
    "pc2" = {
      HostName = "fce40fea-cfb9-4498-91e3-d8ea5cf8e482";
      User = "anais";
      ProxyJump = "fce40fea-cfb9-4498-91e3-d8ea5cf8e482@p.v.bzh:2222";
    };
    # BTS
    "btsProd" = {
      HostName = "lab.sio-brest.fr";
      User = "root";
      Port = 12272;
    };
    "btsTest" = {
      HostName = "lab.sio-estran.fr";
      User = "root";
      Port = 12272;
    };
    "btsTp" = {
      HostName = "lab.sio-estran.fr";
      User = "SARAIVA";
      Port = 12302;
    };
  };
in
{
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = true;
      PubkeyAuthentication = true;
    };
  };

  # `order` est obligatoire et unique. Ces blocs ne se recouvrent pas, donc
  # l'ordre n'a pas d'importance : numérotation automatique.
  programs.ssh.hosts = lib.listToAttrs (
    lib.imap1 (
      i: name:
      lib.nameValuePair name (
        hosts.${name}
        // {
          IdentityFile = "~/.ssh/id_ed25519";
          order = 100 + i;
        }
      )
    ) (lib.attrNames hosts)
  );
}
