# Programmes : Firefox, fastfetch et configuration des shells (Bash, Zsh).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  fastfetchLogo = pkgs.writeText "trans-nixos-logo.txt" (
    builtins.readFile ./assets/fastfetch-logo.txt
  );

  fastfetchConfig = pkgs.writeText "fastfetch-config.jsonc" (
    lib.replaceStrings [ "~/.config/fastfetch/trans-nixos-logo.txt" ] [ "${fastfetchLogo}" ] (
      builtins.readFile ./assets/fastfetch-config.jsonc
    )
  );

  # Gestion CPU Intel P-State : lock / unlock / status
  cpuFreqScript = pkgs.writeShellScriptBin "cpu-freq" ''
    set -euo pipefail

    INTEL_PSTATE="/sys/devices/system/cpu/intel_pstate"
    POLICY_DIR="/sys/devices/system/cpu/cpufreq"

    if [[ $EUID -ne 0 ]]; then
      echo "Erreur : lance cette commande avec sudo."
      exit 1
    fi

    if [[ ! -d "$INTEL_PSTATE" || ! -d "$POLICY_DIR" ]]; then
      echo "Erreur : Intel P-State ou CPUFreq indisponible."
      exit 1
    fi

    case "''${1:-}" in
      lock)
        echo "Locking CPU frequencies..."

        echo 0 > "$INTEL_PSTATE/no_turbo"
        echo 100 > "$INTEL_PSTATE/max_perf_pct"
        echo 100 > "$INTEL_PSTATE/min_perf_pct"

        for p in "$POLICY_DIR"/policy*; do
          [[ -d "$p" ]] || continue

          max=$(cat "$p/cpuinfo_max_freq")

          echo performance > "$p/scaling_governor"
          echo "$max" > "$p/scaling_max_freq"
          echo "$max" > "$p/scaling_min_freq"

          echo "$(basename "$p"): locked at $((max / 1000)) MHz"
        done

        echo "CPU locked at maximum performance."
        ;;

      eco)
        echo "Switching CPU to maximum power saving..."

        echo 1 > "$INTEL_PSTATE/no_turbo"
        echo 0 > "$INTEL_PSTATE/min_perf_pct"

        for p in "$POLICY_DIR"/policy*; do
          [[ -d "$p" ]] || continue

          min=$(cat "$p/cpuinfo_min_freq")
          max=$(cat "$p/cpuinfo_max_freq")

          echo powersave > "$p/scaling_governor"
          echo "$max" > "$p/scaling_max_freq"
          echo "$min" > "$p/scaling_min_freq"
          [[ -w "$p/energy_performance_preference" ]] && echo power > "$p/energy_performance_preference"

          echo "$(basename "$p"): eco (min $((min / 1000)) MHz, turbo off, EPP power)"
        done

        echo "CPU in power-saving mode."
        ;;

      unlock)
        echo "Unlocking CPU frequencies..."

        echo 0 > "$INTEL_PSTATE/no_turbo"
        echo 100 > "$INTEL_PSTATE/max_perf_pct"
        echo 0 > "$INTEL_PSTATE/min_perf_pct"

        for p in "$POLICY_DIR"/policy*; do
          [[ -d "$p" ]] || continue

          min=$(cat "$p/cpuinfo_min_freq")
          max=$(cat "$p/cpuinfo_max_freq")

          echo "$max" > "$p/scaling_max_freq"
          echo "$min" > "$p/scaling_min_freq"
          echo powersave > "$p/scaling_governor"
          [[ -w "$p/energy_performance_preference" ]] && echo balance_performance > "$p/energy_performance_preference"

          echo "$(basename "$p"): dynamic ($((min / 1000))-$((max / 1000)) MHz)"
        done

        echo "CPU unlocked. Dynamic frequency scaling restored."
        ;;

      status)
        echo "Intel P-State: $(cat "$INTEL_PSTATE/status")"
        echo "Turbo: $([[ $(cat "$INTEL_PSTATE/no_turbo") == 0 ]] && echo ON || echo OFF)"
        echo "Min performance: $(cat "$INTEL_PSTATE/min_perf_pct")%"
        echo "Max performance: $(cat "$INTEL_PSTATE/max_perf_pct")%"

        for p in "$POLICY_DIR"/policy*; do
          [[ -d "$p" ]] || continue
          echo "$(basename "$p"): $(cat "$p/scaling_min_freq") - $(cat "$p/scaling_max_freq") kHz ($(cat "$p/scaling_governor"), EPP $(cat "$p/energy_performance_preference" 2>/dev/null || echo n/a))"
        done
        ;;

      *)
        echo "Usage: cpu-freq {lock|eco|unlock|status}"
        exit 1
        ;;
    esac
  '';

  shellAliases = {
    maj = "cd /etc/nixos && sudo nix flake update && sudo nixos-rebuild switch --impure --flake .#fw12";
    fdp = "zeditor /etc/nixos/";
    cpulock = "sudo cpu-freq lock";
    cpueco = "sudo cpu-freq eco";
    cpuunlock = "sudo cpu-freq unlock";
    cpustatus = "sudo cpu-freq status";
    tabkbd = "sudo tablet-kbd";
    tabkbdon = "sudo tablet-kbd on";
    tabkbdoff = "sudo tablet-kbd off";
    tabkbdstatus = "tablet-kbd status";
    ls = "ls --color=auto -F";
    ll = "ls --color=auto -lhF";
    la = "ls --color=auto -lAhF";
    l = "ls --color=auto -CF";
    grep = "grep --color=auto";
    ".." = "cd ..";
    "..." = "cd ../..";
  };

  interactiveShellInit = ''
    export PATH="$HOME/.bun/bin:$PATH"

    # Transfert de fichiers avec le host "pc" (alias SSH)
    # pcsend <fichier_local> [dest depuis ~ du host]
    pcsend() {
      if [ -z "$1" ]; then
        echo "usage: pcsend <fichier_local> [dest depuis ~ du host]"; return 1
      fi
      rsync -avh --progress -- "$1" "pc:''${2:-}"
    }
    # pcget <chemin depuis ~ du host> [dest_locale]
    pcget() {
      if [ -z "$1" ]; then
        echo "usage: pcget <chemin depuis ~ du host> [dest_locale]"; return 1
      fi
      rsync -avh --progress -- "pc:$1" "''${2:-.}"
    }

    if [ -d .git ] || git rev-parse --git-dir >/dev/null 2>&1; then
      onefetch 2>/dev/null || fastfetch
    else
      fastfetch 2>/dev/null || true
    fi

    # Aide-mémoire des commandes custom (icônes JetBrains Nerd Font, couleurs du drapeau trans)
    _cheat_blue=$'\e[38;2;91;206;250m'
    _cheat_pink=$'\e[38;2;245;169;184m'
    _cheat_white=$'\e[38;2;235;235;235m'
    _cheat_dim=$'\e[38;2;130;130;150m'
    _cheat_bold=$'\e[1m'
    _cheat_reset=$'\e[0m'

    _cheat_row() {
      # $1 = icône, $2 = commande, $3 = description
      printf '  %s│%s  %s%b%s  %s%-18s%s %s%s%s\n' \
        "$_cheat_dim" "$_cheat_reset" \
        "$_cheat_pink" "$1" "$_cheat_reset" \
        "$_cheat_bold$_cheat_blue" "$2" "$_cheat_reset" \
        "$_cheat_white" "$3" "$_cheat_reset"
    }

    _cheat_section() {
      printf '  %s│%s\n  %s├─%s %s%s%s\n' \
        "$_cheat_dim" "$_cheat_reset" \
        "$_cheat_dim" "$_cheat_reset" \
        "$_cheat_bold$_cheat_pink" "$1" "$_cheat_reset"
    }

    printf '\n  %s╭─%s %b  %sCustom commands%s\n' \
      "$_cheat_dim" "$_cheat_reset" "$_cheat_blue$_cheat_reset" \
      "$_cheat_bold$_cheat_white" "$_cheat_reset"

    _cheat_section "System"
    _cheat_row '' "maj"               "update flake inputs & rebuild the system"
    _cheat_row '' "fdp"               "open /etc/nixos in Zed"

    _cheat_section "CPU"
    _cheat_row '' "cpulock"           "pin CPU at max frequency"
    _cheat_row '' "cpueco"            "max power saving (turbo off, EPP power)"
    _cheat_row '' "cpuunlock"         "restore dynamic frequency scaling"
    _cheat_row '' "cpustatus"         "show P-State, turbo & frequencies"

    _cheat_section "Transfer (host pc)"
    _cheat_row $'\uf093' "pcsend <f> [dst]"  "send file to pc (dst from host ~)"
    _cheat_row $'\uf019' "pcget <src> [dst]" "fetch from pc (src from host ~)"

    _cheat_section "VPN + killswitch"
    _cheat_row $'' "vpn pause [time]"  "pause VPN + killswitch (15 min default, 0 = no limit)"
    _cheat_row $'' "vpn reprise"       "turn killswitch + VPN back on now"
    _cheat_row $'' "vpn statut"        "show VPN, killswitch & auto-resume state"

    _cheat_section "Touchscreen"
    _cheat_row '' "sudo touch-toggle" "toggle finger touch (stylus stays on)"

    _cheat_section "Tablet mode"
    _cheat_row $'' "tabkbd"            "toggle keyboard when folded"
    _cheat_row $'' "tabkbdon"          "keep keyboard on when folded (before folding!)"
    _cheat_row $'' "tabkbdoff"         "normal tablet mode (keyboard off when folded)"
    _cheat_row $'' "tabkbdstatus"      "show tablet keyboard state"

    printf '  %s│%s\n' "$_cheat_dim" "$_cheat_reset"
    # Petit blåhaj (nf-md-shark) + drapeau trans (emoji 🏳️‍⚧️, Noto Color Emoji)
    printf '  %s╰─%s %s%s%s  %strans %srights %sare %shuman %srights%s  %s%s%s\n' \
      "$_cheat_dim" "$_cheat_reset" \
      "$_cheat_blue" $'\U000F18BA' "$_cheat_reset" \
      "$_cheat_bold$_cheat_blue" "$_cheat_pink" "$_cheat_white" "$_cheat_pink" "$_cheat_blue" "$_cheat_reset" \
      "" $'\U0001F3F3️‍⚧️' ""

    unset -f _cheat_row _cheat_section
    unset _cheat_blue _cheat_pink _cheat_white _cheat_dim _cheat_bold _cheat_reset
  '';

  zshInteractiveExtra = ''
    # --- Options lisibilité / confort ---
    setopt AUTO_CD HIST_IGNORE_ALL_DUPS HIST_FIND_NO_DUPS SHARE_HISTORY APPEND_HISTORY
    unsetopt BEEP NOMATCH

    # Complétion insensible à la casse, menu navigable, couleurs
    zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
    zstyle ':completion:*' menu select
    zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
    zstyle ':completion:*' verbose true
    zstyle ':completion:*' group-name ""
    zstyle ':completion:*:descriptions' format '%F{blue}-- %d --%f'
    zstyle ':completion:*:warnings' format '%F{red}-- no match --%f'

    # Flèches haut/bas : recherche dans l'historique par préfixe
    bindkey '^[[A' history-beginning-search-backward
    bindkey '^[[B' history-beginning-search-forward

    # builtins ls colorés même sans starship
    export LS_COLORS="''${LS_COLORS:-di=1;34:ln=1;36:so=1;35:pi=1;33:ex=1;32:bd=1;33:cd=1;33:su=1;31:sg=1;31:tw=1;34:ow=1;34}"

    # --- Raccourcis de dossiers (cd $S, ls $E) ---
    export S="/share/"
    export E="/home/kisa/Documents/GitHub/Etude/BTS SIO/"
  '';
in
{
  programs.firefox.enable = true;

  environment.systemPackages = [
    cpuFreqScript
  ];

  programs.bash = {
    enable = true;
    inherit shellAliases interactiveShellInit;
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting = {
      enable = true;
      highlighters = [
        "main"
        "brackets"
        "pattern"
      ];
    };
    histSize = 10000;
    inherit shellAliases;
    interactiveShellInit = interactiveShellInit + zshInteractiveExtra;
    ohMyZsh = {
      enable = true;
      # Thème désactivé : c'est Starship qui dessine le prompt.
      theme = "";
      plugins = [
        "git"
        "sudo"
        "dirhistory"
        "history"
        "colored-man-pages"
        "command-not-found"
      ];
    };
  };

  # --- Beau prompt NixOS : Starship ---
  # Lisible : heure, user@host, chemin tronqué, git, nix-shell, durée, code retour.
  programs.starship = {
    enable = true;
    settings = {
      add_newline = true;
      command_timeout = 1000;
      scan_timeout = 10;

      format = "$os$username$hostname$directory$git_branch$git_status$nix_shell$jobs$cmd_duration$time$line_break$character";

      os = {
        disabled = false;
        style = "bold blue";
        symbols.NixOS = " ";
      };

      username = {
        show_always = true;
        style_root = "bold red";
        style_user = "bold cyan";
        format = "[$user]($style)";
      };

      hostname = {
        ssh_only = false;
        trim_at = ".";
        style = "bold yellow";
        format = "[@$hostname]($style) ";
      };

      directory = {
        truncation_length = 4;
        truncate_to_repo = true;
        truncation_symbol = "…/";
        style = "bold blue";
        read_only_style = "red";
        read_only = " 󰌾";
        format = "in [$path]($style)[$read_only]($read_only_style) ";
      };

      git_branch = {
        symbol = " ";
        style = "bold purple";
        format = "on [$symbol$branch]($style) ";
        truncation_length = 30;
      };

      git_status = {
        style = "bold red";
        format = "([\\[$all_status$ahead_behind\\]]($style) )";
        conflicted = "═";
        ahead = "⇡\${count}";
        behind = "⇣\${count}";
        diverged = "⇕⇡\${ahead_count}⇣\${behind_count}";
        up_to_date = "";
        untracked = "?";
        modified = "!";
        staged = "+";
        renamed = "»";
        deleted = "✘";
        stashed = "\\$";
      };

      nix_shell = {
        symbol = " ";
        style = "bold blue";
        format = "via [$symbol$state]($style) ";
        impure_msg = "[impure](bold red)";
        pure_msg = "[pure](bold green)";
        unknown_msg = "[shell](bold yellow)";
      };

      jobs = {
        symbol = "✦";
        style = "bold cyan";
        format = "[$symbol$number]($style) ";
      };

      cmd_duration = {
        min_time = 2000;
        style = "bold yellow";
        format = "took [$duration]($style) ";
      };

      time = {
        disabled = false;
        style = "dimmed white";
        format = "at [$time]($style) ";
        time_format = "%R";
      };

      character = {
        success_symbol = "[➜](bold green) ";
        error_symbol = "[✗](bold red) ";
        vicmd_symbol = "[❮](bold green) ";
      };

      status.disabled = true;

      # Langages : affichés seulement quand pertinent, style discret.
      nodejs.style = "bold green";
      python.style = "bold yellow";
      nix_shell.disabled = false;
    };
  };

  # Configuration fastfetch (logo + config installés dans /etc/xdg/fastfetch).
  environment.etc = {
    "xdg/fastfetch/config.jsonc".source = fastfetchConfig;
    "xdg/fastfetch/trans-nixos-logo.txt".source = fastfetchLogo;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
