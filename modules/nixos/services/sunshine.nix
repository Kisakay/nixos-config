{ config, pkgs, ... }:

# Sunshine: game / desktop streaming host for Moonlight.
#
# Reachable only from the LAN (br0) and the home VPN (wg-home): from the
# phone or fw12, add the host by hand in Moonlight with 10.8.0.10 (mDNS does
# not cross WireGuard). On the LAN it shows up by itself.
#
# First pairing: open https://localhost:47990 on this PC, create the admin
# account, then enter the PIN Moonlight shows in the "PIN" tab.
#
# The NixOS firewall is off on this host (networking.nix), so `openFirewall`
# would do nothing: the `inet sunshine_guard` table below drops Sunshine's
# ports on every other interface instead.
#
# Settings and apps are declared here, so the web UI cannot change them
# (pairing and the admin account still live in ~/.config/sunshine).

let
  basePort = 47989;

  # Sunshine's ports, as offsets from the base port.
  tcpPorts = map (o: basePort + o) [
    (-5)
    0
    1
    21
  ]; # 47984 47989 47990 48010
  udpPorts = map (o: basePort + o) [
    9
    10
    11
    13
    21
  ]; # 47998-48000 48002 48010

  set = ports: builtins.concatStringsSep ", " (map toString ports);

  rules = pkgs.writeText "sunshine-guard.nft" ''
    table inet sunshine_guard
    delete table inet sunshine_guard

    table inet sunshine_guard {
      chain input {
        type filter hook input priority filter; policy accept;
        iifname { "lo", "wg-home", "br0" } accept
        tcp dport { ${set tcpPorts} } drop
        udp dport { ${set udpPorts} } drop
      }
    }
  '';

  # While a stream runs: the LG (HDMI-A-1) is off and the AORUS (DP-2) is
  # scaled up so text stays readable on a laptop or phone. When it ends both
  # go back to the desk layout below. Sunshine's environment carries
  # WAYLAND_DISPLAY, which cosmic-randr needs.
  # If Sunshine dies mid-stream the undo never runs: `screens-restore`, or
  # COSMIC's display settings, bring the desk layout back.
  streamScale = "1.25";

  randr = "${pkgs.cosmic-randr}/bin/cosmic-randr";
  aorus = "DP-2 2560 1440 --refresh 169.998 --pos-x 0 --pos-y 0";
  lg = "HDMI-A-1 2560 1440 --refresh 59.951 --pos-x 2560 --pos-y 0 --transform rotate90";

  streamScreens = pkgs.writeShellScript "sunshine-stream-screens" ''
    ${randr} disable HDMI-A-1
    ${randr} mode ${aorus} --scale ${streamScale}
  '';
  screensRestore = pkgs.writeShellScriptBin "screens-restore" ''
    ${randr} mode ${aorus} --scale 1
    ${randr} enable HDMI-A-1
    ${randr} mode ${lg}
  '';

  nft = "${pkgs.nftables}/bin/nft";
  steam = "${config.programs.steam.package}/bin/steam";
  setsid = "${pkgs.util-linux}/bin/setsid";
in
{
  environment.systemPackages = [ screensRestore ];

  services.sunshine = {
    enable = true;
    autoStart = true;
    # DRM/KMS capture: the only capture method that works under COSMIC.
    capSysAdmin = true;
    openFirewall = false;

    settings = {
      port = basePort;
      sunshine_name = config.networking.hostName;
      capture = "kms";
      # AORUS FI32Q, the main screen (HDMI-A-1 is the LG UltraFine).
      # Use the connector name, not an index: when a session starts, Sunshine
      # looks output_name up among connector names and falls back to the
      # first screen (the LG) when given a bare number.
      output_name = "DP-2";
      global_prep_cmd = builtins.toJSON [
        {
          do = "${streamScreens}";
          undo = "${screensRestore}/bin/screens-restore";
        }
      ];
      encoder = "vaapi"; # RX 7600 XT, radeonsi (hardware/amd-gpu.nix)
      # Web UI only from private addresses (LAN, 10.8.0.x).
      origin_web_ui_allowed = "lan";
    };

    applications.apps = [
      {
        name = "Bureau";
        image-path = "desktop.png";
      }
      {
        name = "Steam Big Picture";
        image-path = "steam.png";
        detached = [ "${setsid} ${steam} steam://open/bigpicture" ];
        prep-cmd = [
          {
            do = "";
            undo = "${setsid} ${steam} steam://close/bigpicture";
          }
        ];
      }
    ];
  };

  systemd.services.sunshine-guard = {
    description = "Sunshine reachable only from LAN and wg-home";
    wantedBy = [ "sysinit.target" ];
    before = [ "network-pre.target" ];
    after = [ "systemd-modules-load.service" ];
    unitConfig.DefaultDependencies = false;
    reloadIfChanged = true;

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${nft} -f ${rules}";
      ExecReload = "${nft} -f ${rules}";
      ExecStop = "${nft} delete table inet sunshine_guard";
    };
  };
}
