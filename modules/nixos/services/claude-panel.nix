{ pkgs, ... }:

let
  System = import ../../../hosts/computer/username.nix;
  home = "/home/${System.Username}";
in
{
  # Claude Code sessions in a browser, on the wg-home address only:
  # http://10.8.0.10:8790. Password: `bun server.ts passwd` in the project.
  systemd.services.claude-panel = {
    description = "Claude Code sessions web panel";
    wantedBy = [ "multi-user.target" ];
    after = [ "wireguard-wg-home.service" ];
    wants = [ "wireguard-wg-home.service" ];
    startLimitIntervalSec = 0;

    environment = {
      PANEL_HOST = "10.8.0.10";
      PANEL_PORT = "8790";
    };

    serviceConfig = {
      User = System.Username;
      WorkingDirectory = "${home}/Documents/Code/GitLab/claude-panel";
      # Login shell: sessions started from the panel get the usual PATH.
      ExecStart = "${pkgs.zsh}/bin/zsh -lc 'exec ${pkgs.bun}/bin/bun server.ts'";
      Restart = "always";
      RestartSec = 10;
      # The first `claude` call may start Claude Code's daemon in this cgroup:
      # restarting the panel must not kill the sessions it runs.
      KillMode = "process";
    };
  };
}
