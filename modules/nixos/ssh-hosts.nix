# SSH client shortcuts, same names as on fw12.
# The home network is reached through the wg-home VPN.
{ lib, ... }:

let
  hosts = {
    # Home
    "h0" = {
      HostName = "192.168.10.254"; # router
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
    "fw12" = {
      HostName = "10.8.0.11";
      User = "kisa";
    };

    # Outside
    "h3" = {
      HostName = "51.255.166.135"; # VPS
      # Le port 22 public mène au SSH de Gitea (ssh.v.bzh).
      Port = 2200;
      User = "debian";
    };
    "nc" = {
      HostName = "nc.ihorizon.org";
      User = "root";
    };
  };
in
{
  # `order` is mandatory and unique. These blocks do not overlap, so any order
  # works: number them automatically.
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
