{ inputs, pkgs, ... }:

{
  # Discord Phoenix: Discord's native client (beta), official build unlocked by
  # DiscordPhoenixPatcher.
  environment.systemPackages = [
    inputs.discord-phoenix.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # Rich Presence des applis Flatpak (Dolphin…) : dans leur bac à sable,
  # discord-ipc-0 pointe vers le dossier du Discord Flatpak. Ce relais y
  # expose le socket du Discord natif, même après un redémarrage de Discord.
  systemd.user.services.discord-ipc-flatpak = {
    description = "Discord IPC relay for Flatpak apps";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p %t/app/com.discordapp.Discord";
      ExecStart = "${pkgs.socat}/bin/socat UNIX-LISTEN:%t/app/com.discordapp.Discord/discord-ipc-0,unlink-early,fork UNIX-CONNECT:%t/discord-ipc-0";
      Restart = "on-failure";
    };
  };
}
