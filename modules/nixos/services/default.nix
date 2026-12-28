let
  System = import ../../../hosts/computer/username.nix;
in
{
  imports = [
    ./claude-panel.nix
    ./flatpak.nix
    ./pm2.nix
    ./postgresql.nix
    ./ollama.nix
    ./wireguard.nix
    ./vpn.nix
    ./sftp.nix
    ./sharepoint.nix
    ./sunshine.nix
  ];

  sharepoint.localUser = System.Username;
}
