{ pkgs, ... }:

# niri + Noctalia session.
#
# Settings live in rice/niri and rice/noctalia, linked from ~/.config: they
# reload on save, no rebuild.

let
  user = "kisa";
  rice = "/etc/nixos/rice";

  # `focus-or-launch <app-id regex> <command…>`: focuses the app's window (the
  # next one if it already has focus), launches the app if it is not open.
  focusOrLaunch = pkgs.writeShellApplication {
    name = "focus-or-launch";
    runtimeInputs = [
      pkgs.niri
      pkgs.jq
    ];
    text = ''
      pattern="$1"
      shift
      id="$(niri msg --json windows | jq -r --arg re "$pattern" '
        [.[] | select((.app_id // "") | test($re; "i"))] | sort_by(.id) as $w
        | ($w | map(.is_focused) | index(true)) as $i
        | if ($w | length) == 0 then empty
          elif $i == null then $w[0].id
          else $w[($i + 1) % ($w | length)].id end')"
      if [ -n "$id" ]; then
        exec niri msg action focus-window --id "$id"
      fi
      exec niri msg action spawn -- "$@"
    '';
  };

  # Used by the kisakay/tasks plugin (rice/noctalia/plugins/tasks).
  googleTasks = pkgs.writeShellApplication {
    name = "google-tasks";
    runtimeInputs = [
      pkgs.python3
      pkgs.systemd
    ];
    text = ''
      exec python3 ${./scripts/google-tasks.py} "$@"
    '';
  };

  communityPlugins = pkgs.fetchFromGitHub {
    owner = "noctalia-dev";
    repo = "community-plugins";
    rev = "2aa247e8fcfee57e520048e02eca3e33dfebfe67";
    hash = "sha256-cJDeFpjLFszUTJ5JPPT2T3RWjtG10Vxiuc1Yy/8shgM=";
  };

  officialPlugins = pkgs.fetchFromGitHub {
    owner = "noctalia-dev";
    repo = "official-plugins";
    rev = "0f2a361af7d3e9fc3f7c23215ac7df2cfbcf9196";
    hash = "sha256-YusIGAgoCIaLmRJ54q4bW4uJXnNrUALJ0D95wdgw9Hw=";
  };

  # Plugins pinned to a reviewed version. claudecode can renew the OAuth token of
  # ~/.claude/.credentials.json by itself; racing Claude Code for it can log it
  # out. Without a refresh token it only reads the one Claude Code maintains.
  noctaliaPlugins = pkgs.runCommand "noctalia-plugins" { } ''
    out=$out/share/noctalia-plugins
    mkdir -p "$out"
    cp -r ${communityPlugins}/claudecode ${officialPlugins}/screen_recorder "$out/"
    chmod -R u+w "$out"
    substituteInPlace "$out/claudecode/get-claude-usage" --replace-fail \
      "refresh_token=\$(jq -r '.claudeAiOauth.refreshToken // \"\"' \"\$creds_file\" 2>/dev/null || echo \"\")" \
      'refresh_token=""'
  '';

  # Wallpaper carousel in the app launcher.
  carouselApp = pkgs.makeDesktopItem {
    name = "wallpaper-carousel";
    desktopName = "Wallpaper carousel";
    comment = "Change the wallpaper every X minutes, hours or days";
    exec = "noctalia msg panel-open kisakay/carousel:panel";
    icon = "preferences-desktop-wallpaper";
    categories = [ "Settings" ];
    keywords = [
      "wallpaper"
      "background"
      "slideshow"
      "fond"
      "ecran"
    ];
  };
in
{
  programs.niri = {
    enable = true;
    useNautilus = false; # GTK file picker: Nautilus pulls in GNOME's indexer
  };

  programs.noctalia = {
    enable = true;
    systemd.enable = true;
    systemd.target = "niri.service";
  };

  # Reopens the last session's apps where they were. To start afresh, delete
  # ~/.local/state/niri-session/session.json while logged out.
  systemd.user.services.niri-session = {
    description = "Save and restore the niri session";
    wantedBy = [ "niri.service" ];
    partOf = [ "graphical-session.target" ];
    after = [
      "graphical-session.target"
      "noctalia.service"
    ];
    path = [ pkgs.systemd ];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 -u ${./scripts/niri-session.py}";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  environment.pathsToLink = [ "/share/noctalia-plugins" ];

  environment.systemPackages = [
    carouselApp
    focusOrLaunch
    googleTasks
    pkgs.gnome-online-accounts-gtk # connects the Google account
    noctaliaPlugins
    pkgs.xwayland-satellite # X11 apps (Steam, games): niri starts it on demand
    pkgs.bibata-cursors
    pkgs.slurp # area selection for the screen recorder
    pkgs.libnotify # feedback of the tablet shortcuts
  ];

  # Gives google-tasks access to the account; credentials stay in the keyring.
  services.gnome.gnome-online-accounts.enable = true;

  # External screens brightness (DDC/CI): /dev/i2c-* for the i2c group.
  hardware.i2c.enable = true;
  users.users.${user}.extraGroups = [ "i2c" ];

  systemd.user.tmpfiles.users.${user}.rules = [
    "d %h/.config/niri 0755 - - -"
    "d %h/.config/noctalia 0755 - - -"
    "d %h/.config/cosmic 0755 - - -"
    "d %h/.local/share/google-tasks 0700 - - -"
    "d %h/Pictures/Screenshots 0755 - - -"
    "L %h/.config/niri/config.kdl - - - - ${rice}/niri/config.kdl"
    "L %h/.config/niri-mimeapps.list - - - - ${rice}/niri/mimeapps.list"
    "L %h/.config/noctalia/config.toml - - - - ${rice}/noctalia/config.toml"
  ]
  # COSMIC apps: settings and theme. The apps write in there: changes made in
  # their windows show up in git.
  ++ map (name: "L %h/.config/cosmic/com.system76.${name} - - - - ${rice}/cosmic/com.system76.${name}") [
    "CosmicEdit"
    "CosmicFiles"
    "CosmicTheme.Dark"
    "CosmicTheme.Light"
    "CosmicTheme.Mode"
    "CosmicTk"
  ];
}
