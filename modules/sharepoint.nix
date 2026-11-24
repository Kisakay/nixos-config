# Mounts my disk.v.bzh FTP space on /share (rclone + FUSE, explicit FTPS).
#
# Self-contained: add it to the imports of any machine.
# The password lives outside the repo and the Nix store (see `passwordFile`);
# set it with `sharepoint-passwd`.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  username = "anais@disk.v.bzh";
  host = "disk.v.bzh";
  port = 21;
  # Relative to the FTP account root.
  remotePath = "/";

  mountPoint = "/share";

  cfg = config.sharepoint;
  group = config.users.users.${cfg.localUser}.group;

  mountScript = pkgs.writeShellScript "sharepoint-mount" ''
    set -eu
    # Passed through the environment so it never shows up in `ps`.
    RCLONE_FTP_PASS="$(${pkgs.rclone}/bin/rclone obscure - < "$CREDENTIALS_DIRECTORY/password")"
    export RCLONE_FTP_PASS

    # The server presents a shared hosting certificate, not one for disk.v.bzh.
    #
    # Timeouts: an unreachable server must turn into an I/O error quickly,
    # never into processes stuck in D state on the FUSE mount (anything that
    # scans mount points, e.g. cosmic-files looking for .Trash-$UID dirs).
    # No --ftp-concurrency: rclone documents it as deadlock-prone, and once
    # its slots are held (dead connections after a suspend, open VFS handles)
    # every new request waits for a slot forever, with no timeout and no log.
    # That is what froze /share on 2026-11-24 after a 7 h suspend.
    exec ${pkgs.rclone}/bin/rclone mount ":ftp:${remotePath}" ${mountPoint} \
      --config /dev/null \
      --ftp-host ${host} \
      --ftp-port ${toString port} \
      --ftp-user ${lib.escapeShellArg username} \
      --ftp-explicit-tls \
      --ftp-no-check-certificate \
      --ftp-idle-timeout 20s \
      --ftp-shut-timeout 10s \
      --ftp-close-timeout 10s \
      --contimeout 10s \
      --timeout 30s \
      --low-level-retries 2 \
      --vfs-cache-mode writes \
      --cache-dir "$CACHE_DIRECTORY" \
      --dir-cache-time 30s
  '';

  passwdScript = pkgs.writeShellScriptBin "sharepoint-passwd" ''
    set -eu
    [ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"

    file=${lib.escapeShellArg cfg.passwordFile}
    if [ -s "$file" ]; then
      printf 'A password is already stored (%s). Replace it? [y/N] ' "$file"
      read -r ans
      case "$ans" in y|Y) ;; *) echo "Unchanged."; exit 0 ;; esac
    fi

    printf 'FTP password for ${username}: '
    stty -echo; trap 'stty echo' EXIT
    IFS= read -r pass; stty echo; echo
    [ -n "$pass" ] || { echo "Empty password, aborting." >&2; exit 1; }

    umask 077
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$pass" > "$file.tmp" && mv "$file.tmp" "$file"
    echo "Saved to $file."

    systemctl reset-failed sharepoint.service 2>/dev/null || true
    systemctl restart sharepoint.service && echo "${mountPoint} mounted." \
      || echo "Mount failed: journalctl -u sharepoint -e" >&2
  '';
in
{
  options.sharepoint = {
    localUser = lib.mkOption {
      type = lib.types.str;
      default = "kisa";
      description = "Local user owning the /share mount.";
    };

    passwordFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/nixos-local/sharepoint-password";
      description = "File (outside the repo) holding the FTP password.";
    };
  };

  config = {
    environment.systemPackages = [
      pkgs.rclone
      passwdScript
    ];

    system.activationScripts.sharepoint-password = ''
      if [ ! -s ${lib.escapeShellArg cfg.passwordFile} ]; then
        echo "sharepoint: no password set, run 'sudo sharepoint-passwd' to mount ${mountPoint}." >&2
      fi
    '';

    # Kernel-side safety net (Linux >= 6.14): a FUSE request left unanswered
    # for this many seconds aborts the connection instead of blocking callers
    # in uninterruptible sleep forever (kill -9 cannot free them). rclone then
    # exits and the service below remounts. Well above rclone's own worst case
    # (2 tries x (10s connect + 30s I/O) + close), so it only fires on a real
    # hang. Global: also applies to gvfsd-fuse and the document portal; set to
    # 0 to disable. Only affects FUSE mounts created after it is applied.
    boot.kernel.sysctl."fs.fuse.default_request_timeout" = lib.mkDefault 120;

    systemd.tmpfiles.rules = [
      "d ${mountPoint} 0755 ${cfg.localUser} ${group} -"
    ];

    systemd.services.sharepoint = {
      description = "FTPS mount ${username} -> ${mountPoint}";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];
      # For the setuid fusermount3 wrapper.
      path = [ "/run/wrappers" ];

      unitConfig = {
        ConditionPathExists = cfg.passwordFile;
        # Avoid getting banned by the host's fail2ban on a wrong password:
        # at most 4 attempts per 10 min. With the backoff below (30s, ~70s,
        # ~2.5min, ~6min, ... up to 30min) this limit is never reached, so
        # the mount keeps retrying through a long outage instead of giving up.
        StartLimitIntervalSec = 600;
        StartLimitBurst = 4;
      };

      serviceConfig = {
        Type = "notify";
        User = cfg.localUser;
        Group = group;
        LoadCredential = "password:${cfg.passwordFile}";
        CacheDirectory = "sharepoint";
        ExecStart = mountScript;
        ExecStopPost = "-/run/wrappers/bin/fusermount3 -uz ${mountPoint}";
        # rclone exits on SIGTERM with 143: a normal stop, not a failure.
        SuccessExitStatus = "143";
        # "always": when the kernel aborts a hung FUSE connection, rclone's
        # exit status is not guaranteed to be non-zero.
        Restart = "always";
        RestartSec = "30s";
        RestartSteps = 5;
        RestartMaxDelaySec = "30min";
        # NewFs connects to the server: bounded by --contimeout.
        TimeoutStartSec = "60s";
        TimeoutStopSec = "20s";
      };
    };
  };
}
