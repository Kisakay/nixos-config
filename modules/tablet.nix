{ pkgs, ... }:

# Tablet mode: on-screen keyboard, automatic rotation, finger gestures and a side
# bar with big buttons (rice/noctalia/config.toml, [bar.tablet]).
#
# Folding the screen turns it on (switch-events in rice/niri/config.kdl); the
# tablet button in the top bar or Super+Shift+O do it by hand.

let
  screen = "eDP-1";
  touchscreen = "ILIT2901:00 222A:5539"; # the stylus has its own name

  tabletMode = pkgs.writeShellApplication {
    name = "tablet-mode";
    runtimeInputs = with pkgs; [
      coreutils
      iio-niri
      libnotify
      niri
      noctalia
      systemd
    ];
    text = ''
      state="$XDG_RUNTIME_DIR/tablet-mode"
      keyboard() { systemctl --user kill --signal="$1" screen-keyboard.service || true; }
      rotation_lock() { iio-niri msg --quiet lock-rotation "$1" || true; }

      on() {
        touch "$state"
        noctalia msg bar-show tablet || true
        keyboard SIGUSR2
        rotation_lock false
      }

      off() {
        rm -f "$state" "$state.locked"
        noctalia msg bar-hide tablet || true
        keyboard SIGUSR1
        rotation_lock true
        niri msg output ${screen} transform normal || true
      }

      case "''${1:-toggle}" in
        on) on ;;
        off) off ;;
        toggle) if [ -e "$state" ]; then off; else on; fi ;;
        # Noctalia just started: it shows every bar.
        sync) if [ ! -e "$state" ]; then noctalia msg bar-hide tablet; fi ;;
        keyboard) keyboard SIGRTMIN ;;
        rotation)
          if [ -e "$state.locked" ]; then
            rm -f "$state.locked"
            rotation_lock false
            notify-send "Rotation" "Follows the screen"
          else
            touch "$state.locked"
            rotation_lock true
            notify-send "Rotation" "Locked"
          fi
          ;;
        *)
          echo "usage: tablet-mode [on|off|toggle|keyboard|rotation]" >&2
          exit 1
          ;;
      esac
    '';
  };

  # touch-gesture <edge|swipe> <side the finger comes from: 0 top, 1 right,
  # 2 bottom, 3 left>. lisgd only knows the panel's own sides: turn them with
  # the current rotation.
  touchGesture = pkgs.writeShellApplication {
    name = "touch-gesture";
    runtimeInputs = with pkgs; [
      jq
      niri
      noctalia
    ];
    text = ''
      transform="$(niri msg --json outputs | jq -r '."${screen}".logical.transform // "Normal"')"
      case "$transform" in
        90) turn=1 ;;
        180) turn=2 ;;
        270) turn=3 ;;
        *) turn=0 ;;
      esac
      case "$1$((($2 + turn) % 4))" in
        edge0) noctalia msg panel-toggle control-center ;;
        edge1 | swipe1) niri msg action focus-column-right ;;
        edge2) niri msg action toggle-overview ;;
        edge3 | swipe3) niri msg action focus-column-left ;;
        swipe0) niri msg action focus-workspace-up ;;
        swipe2) niri msg action focus-workspace-down ;;
      esac
    '';
  };

  gesture =
    fingers: direction: edge: action:
    "-g '${fingers},${direction},${edge},*,R,${touchGesture}/bin/touch-gesture ${action}'";

  niriService = {
    partOf = [ "niri.service" ];
    after = [ "niri.service" ];
    wantedBy = [ "niri.service" ];
  };
in
{
  environment.systemPackages = [ tabletMode ];

  # Without it the kernel misses the fold sensor: it has to load before
  # soc_button_array (same fix as nixos-hardware).
  boot.initrd.kernelModules = [ "pinctrl_tigerlake" ];

  # Rotation, locked until the screen is folded.
  services.iio-niri = {
    enable = true;
    extraArgs = [
      "--monitor"
      screen
      "--lock-rotation"
    ];
  };

  # Lets the logged-in user read this touchscreen, and no other input device.
  services.udev.packages = [
    (pkgs.writeTextDir "lib/udev/rules.d/70-touchscreen.rules" ''
      SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="${touchscreen}", SYMLINK+="input/touchscreen", TAG+="uaccess"
    '')
  ];

  systemd.user.services.screen-keyboard = niriService // {
    description = "On-screen keyboard (hidden until tablet-mode shows it)";
    serviceConfig = {
      ExecStart = toString [
        "${pkgs.wvkbd}/bin/wvkbd-mobintl --hidden"
        "-H 380 -L 300 -R 10"
        "-l full,special,emoji --landscape-layers full,special,emoji"
        "--fn 'JetBrainsMono Nerd Font 18'"
        "--bg 0f171eee --fg 24323d --fg-sp 1a252e --press a5d8f3 --press-sp a5d8f3"
        "--text ffffff --text-sp ffffff --text-press 0f171e --text-press-sp 0f171e"
      ];
      Restart = "on-failure";
      RestartSec = 2;
    };
  };

  # Swipes from an edge with one finger, anywhere with three.
  systemd.user.services.touch-gestures = niriService // {
    description = "Touchscreen gestures";
    unitConfig.StartLimitIntervalSec = 0;
    serviceConfig = {
      ExecStart = toString [
        "${pkgs.lisgd}/bin/lisgd -d /dev/input/touchscreen -w 1920 -h 1200 -r 35"
        (gesture "1" "UD" "T" "edge 0")
        (gesture "1" "RL" "R" "edge 1")
        (gesture "1" "DU" "B" "edge 2")
        (gesture "1" "LR" "L" "edge 3")
        (gesture "3" "UD" "*" "swipe 0")
        (gesture "3" "RL" "*" "swipe 1")
        (gesture "3" "DU" "*" "swipe 2")
        (gesture "3" "LR" "*" "swipe 3")
      ];
      Restart = "on-failure";
      RestartSec = 10;
    };
  };
}
