# Mode tablette : garder clavier + touchpad actifs quand l'écran est plié.
# Sur le Framework 12, c'est l'EC (firmware) qui coupe le clavier en mode tablette,
# indépendamment de l'OS. On force donc l'EC en mode "laptop" via framework_tool.
# (L'EC ne permet pas de relire l'override : l'état est mémorisé dans /run, remis à
#  zéro au redémarrage, comme l'override lui-même côté EC.)
{ pkgs, ... }:

let
  fwTool = "${pkgs.framework-tool}/bin/framework_tool";

  tabletKbd = pkgs.writeShellScriptBin "tablet-kbd" ''
    # Usage : tablet-kbd [on|off|status]   (sans argument = bascule)
    STATE=/run/tablet-kbd
    cur=$(cat "$STATE" 2>/dev/null || echo 0)

    case "''${1:-toggle}" in
      on)     new=1 ;;
      off)    new=0 ;;
      status)
        if [[ "$cur" == 1 ]]; then echo "Keyboard stays on when folded"
        else echo "Keyboard turns off when folded (normal)"; fi
        exit 0 ;;
      *)      new=$((1 - cur)) ;;
    esac

    if [[ $EUID -ne 0 ]]; then
      echo "Error: run this command with sudo."; exit 1
    fi

    if [[ "$new" == 1 ]]; then
      ${fwTool} --tablet-mode laptop >/dev/null || exit 1
      echo "Keyboard stays on when folded"
    else
      ${fwTool} --tablet-mode auto >/dev/null || exit 1
      echo "Keyboard turns off when folded (normal)"
    fi
    echo "$new" > "$STATE"
  '';
in
{
  environment.systemPackages = [ tabletKbd pkgs.framework-tool ];

  # Bascule sans mot de passe (alias / Super+Shift+K).
  security.sudo.extraRules = [
    {
      groups = [ "wheel" ];
      commands = [
        {
          command = "/run/current-system/sw/bin/tablet-kbd";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];
}
