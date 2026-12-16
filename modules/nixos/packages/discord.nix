{ inputs, pkgs, ... }:

let
  discordSettings = pkgs.writeText "discord-settings.json" ''
    {
      "SKIP_HOST_UPDATE": true
    }
  '';

  System = import ../../../hosts/computer/username.nix;

  # Nightcord core, built against our own nixpkgs (not the flake's pinned one).
  nightcordCore = pkgs.callPackage "${inputs.nightcord}/default.nix" {
    src = inputs.nightcord;
    gitHash = inputs.nightcord.rev or "unknown";
  };

  # Nightcord injection: app.asar becomes a folder that loads the Nightcord
  # patcher, which then loads the original Discord (_app.asar). The nixpkgs
  # "discord" is an FHS wrapper, so the patch goes on unwrappedDiscord.
  discordBase = pkgs.discord.override {
    withTTS = false;
  };

  discord-nightcord = discordBase.override {
    unwrappedDiscord = discordBase.unwrappedDiscord.overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        # Discord 1.0.171 dropped the legacy module updater: without
        # localModulesRoot it can't find discord_desktop_core and quits.
        # Same fix as nixpkgs 6199c76 (not yet in nixos-unstable); idempotent.
        ${pkgs.jq}/bin/jq --arg root "$out/opt/Discord/modules" \
          '. + { disableUpdater: true, localModulesRoot: $root }' \
          $out/opt/Discord/resources/build_info.json > build_info.json
        install -m444 build_info.json $out/opt/Discord/resources/build_info.json

        mv $out/opt/Discord/resources/app.asar $out/opt/Discord/resources/_app.asar
        mkdir $out/opt/Discord/resources/app.asar
        echo '{"name":"discord","main":"index.js"}' > $out/opt/Discord/resources/app.asar/package.json
        echo 'require("${nightcordCore}/share/nightcord/patcher.js")' > $out/opt/Discord/resources/app.asar/index.js
      '';
    });
  };
in
{
  imports = [ inputs.nightcord.nixosModules.default ];

  programs.nightcord = {
    enable = true;
    package = discord-nightcord;
  };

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

  system.activationScripts.discordSettings.text = ''
    install -d -o ${System.Username} -g users /home/${System.Username}/.config/discord

    if [ ! -e /home/${System.Username}/.config/discord/settings.json ]; then
      install -o ${System.Username} -g users \
        ${discordSettings} \
        /home/${System.Username}/.config/discord/settings.json
    fi
  '';
}
