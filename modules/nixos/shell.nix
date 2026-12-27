{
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

  System = import ../../hosts/computer/username.nix;

  # Shared by bash and zsh (same shell as on fw12).
  shellAliases = {
    fdp = "zeditor /etc/nixos/";
    maj = "cd /etc/nixos && sudo nix flake update && sudo nixos-rebuild switch --impure --flake .#computer";
    flake_update = "sudo nix flake lock --update-input qxchat-src /etc/nixos";
    whatsmyip = "curl ifconfig.me; echo";
    monitoring = "ping 1.1.1.1 -D | tee ping.log";
    bat = "acpi";

    c = "oco .";
    ncc = "ssh -L 3000:127.0.0.1:3000 nc";
    # `claude` itself opens the Discord channel, see claudeWrapper.
    cdc = "claude";
  };

  # `claude` always starts with its own Discord channel
  # (~/.claude/local-plugins/discord-session). Subcommands, one-shot modes and
  # non-terminal use go straight to the real binary: `command claude` does too.
  claudeWrapper = ''
      claude() {
        local arg
        local mcp="$HOME/.claude/local-plugins/discord-session/mcp.json"

        if [ ! -t 0 ] || [ ! -t 1 ] || [ ! -f "$mcp" ]; then
          command claude "$@"
          return
        fi

        case "$1" in
          accept-program|agents|attach|auth|auto-mode|daemon|doctor|gateway|import|install|kill|logs|mcp|plugin|plugins|purge|respawn|rm|setup-token|stop|ultrareview|update|upgrade)
            command claude "$@"
            return
            ;;
        esac

        for arg in "$@"; do
          case "$arg" in
            -p|--print|-h|--help|-v|--version|--bg|--background|--bare|--cloud|--cloud=*|--desktop|--mcp-config|--mcp-config=*|--)
              command claude "$@"
              return
              ;;
          esac
        done

        # Without arguments, pick up the last conversation of this folder, if any.
        if [ "$#" -eq 0 ]; then
          local sessions="$HOME/.claude/projects/$(printf '%s' "$PWD" | sed 's/[^a-zA-Z0-9]/-/g')"
          if [ -n "$(find "$sessions" -maxdepth 1 -name '*.jsonl' -print -quit 2>/dev/null)" ]; then
            set -- --continue
          fi
        fi

        # Flags go last: --mcp-config takes several values and would swallow a prompt.
        command claude "$@" --mcp-config "$mcp" \
          --dangerously-load-development-channels server:discord-session
      }
  '';

  interactiveShellInit = claudeWrapper + ''
      export BUN_INSTALL="$HOME/.bun"
      export PATH="$BUN_INSTALL/bin:$PATH"
      export PATH="$PATH:/home/${System.Username}/.spicetify"
      export PATH="$HOME/.local/bin:$PATH"

      export ANT_INSTALL="$HOME/.ant"
      export PATH="$ANT_INSTALL/bin:$PATH"

      export NVM_DIR="$HOME/.config/nvm"
      [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
      # nvm's completion is written for bash.
      [ -n "$BASH_VERSION" ] && [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"

      if [ -d .git ] || git rev-parse --git-dir > /dev/null 2>&1; then
        onefetch
      else
        fastfetch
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
      _cheat_row '' "c"                 "commit message with opencommit"
      _cheat_row '' "whatsmyip"         "public IP address"

      _cheat_section "VPN + killswitch"
      _cheat_row $'' "vpn pause [time]"  "pause VPN + killswitch (15 min default, 0 = no limit)"
      _cheat_row $'' "vpn reprise"       "turn killswitch + VPN back on now"
      _cheat_row $'' "vpn statut"        "show VPN, killswitch & auto-resume state"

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
  '';
in
{
  programs.bash = {
    enable = true;
    inherit shellAliases interactiveShellInit;
  };

  # Login shell: zsh, with oh-my-zsh's plugins and Starship's prompt, as on fw12.
  users.users.${System.Username}.shell = pkgs.zsh;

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

  environment.etc = {
    "xdg/fastfetch/config.jsonc".source = fastfetchConfig;
    "xdg/fastfetch/trans-nixos-logo.txt".source = fastfetchLogo;
  };
}
