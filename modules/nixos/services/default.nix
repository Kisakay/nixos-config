let
  System = import ../../../hosts/computer/username.nix;
in
{
  imports = [
    ./claude-panel.nix
    ./flatpak.nix
    ./pm2.nix
    ./postgresql.nix
    # Off until nixpkgs fixes ollama-vulkan 0.40.25 (its llama.cpp
    # downloads shaderc at build time, no network in the sandbox).
    # ./ollama.nix
    ./wireguard.nix
    ./vpn.nix
    ./sftp.nix
    ./sharepoint.nix
    ./sunshine.nix
  ];

  sharepoint.localUser = System.Username;
}
