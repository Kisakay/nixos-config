{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    libreoffice-stable
    # geogebra

    hunspell
    hunspellDicts.fr-moderne

    xlsx2csv
  ];
}
