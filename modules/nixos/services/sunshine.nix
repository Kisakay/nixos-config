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
        iifname { "lo", "wg-home" } accept
        # br0 also carries public IPv6 from the Internet: local sources only.
        iifname "br0" ip saddr 192.168.2.0/24 accept
        iifname "br0" ip6 saddr { fe80::/10, fc00::/7 } accept
        tcp dport { ${set tcpPorts} } drop
        udp dport { ${set udpPorts} } drop
      }
    }
  '';

  # While a stream runs: the LG (HDMI-A-1) is off and the AORUS (DP-2) takes
  # the mode closest to the client's screen, so the picture fills it without
  # black bars, and is scaled up so text stays readable. When it ends both
  # go back to the desk layout below. Sunshine's environment carries
  # NIRI_SOCKET and SUNSHINE_CLIENT_WIDTH/HEIGHT.
  # If Sunshine dies mid-stream the undo never runs: `screens-restore` brings
  # the desk layout back.

  # Scale for the AORUS at 2560 px wide; smaller modes get a smaller scale so
  # the desktop keeps the same apparent size (1680x1050 -> 1.15).
  streamScale = "1.75";

  niri = "${pkgs.niri}/bin/niri";

  # Mode for the client (fw12 asks 1920x1200, the AORUS has no such mode):
  #   1. the client's exact resolution, if the AORUS has it;
  #   2. else the largest mode with the client's aspect ratio that is no
  #      bigger than the client (fw12 -> 1680x1050, Sunshine scales it up);
  #   3. else the smallest mode with that aspect ratio (1280x800 -> 1440x900);
  #   4. else the desk mode, 2560x1440 (black bars on the client).
  # The highest refresh rate wins among equal resolutions.
  streamScreens = pkgs.writeShellApplication {
    name = "sunshine-stream-screens";
    runtimeInputs = with pkgs; [
      gawk
      jq
      niri
    ];
    text = ''
      cw="''${SUNSHINE_CLIENT_WIDTH:-2560}"
      ch="''${SUNSHINE_CLIENT_HEIGHT:-1440}"

      # "width height refresh" for each DP-2 mode.
      # niri reports millihertz and wants exactly three decimals back.
      modes="$(niri msg --json outputs | jq -r '
        .["DP-2"].modes[] | "\(.width) \(.height) \(.refresh_rate)"' |
        awk '{ printf "%d %d %.3f\n", $1, $2, $3 / 1000 }')"

      pick="$(echo "$modes" | awk -v cw="$cw" -v ch="$ch" '
        function better(w, h, f) {
          return w * h > bw * bh || (w * h == bw * bh && f > bf)
        }
        $1 == cw && $2 == ch && $3 > ef { ew = $1; eh = $2; ef = $3 }
        {
          d = $1 * ch - $2 * cw; if (d < 0) d = -d
          same = d <= 0.01 * $1 * ch
        }
        same && $1 <= cw && $2 <= ch && better($1, $2, $3) { bw = $1; bh = $2; bf = $3 }
        same && $1 > cw && (!uw || $1 * $2 < uw * uh || ($1 * $2 == uw * uh && $3 > uf)) {
          uw = $1; uh = $2; uf = $3
        }
        END {
          if (ew) print ew, eh, ef
          else if (bw) print bw, bh, bf
          else if (uw) print uw, uh, uf
          else print 2560, 1440, 169.998
        }')"

      read -r w h hz <<<"$pick"
      scale="$(awk -v s=${streamScale} -v w="$w" 'BEGIN { printf "%.2f", int(s * w / 2560 * 20 + 0.5) / 20 }')"

      niri msg output HDMI-A-1 off
      niri msg output DP-2 mode "''${w}x''${h}@''${hz}"
      niri msg output DP-2 scale "$scale"
    '';
  };
  screensRestore = pkgs.writeShellScriptBin "screens-restore" ''
    # Same layout as rice/niri/config.kdl.
    ${niri} msg output DP-2 mode 2560x1440@169.998
    ${niri} msg output DP-2 scale 1
    ${niri} msg output DP-2 position set 0 0
    ${niri} msg output HDMI-A-1 on
    exec ${niri} msg output HDMI-A-1 position set 2560 0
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
    # DRM/KMS capture: does not depend on the compositor.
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
          do = "${streamScreens}/bin/sunshine-stream-screens";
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
