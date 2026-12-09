{ pkgs, ... }:

{
  services.mysql = {
    enable = true;
    package = pkgs.mariadb;
    ensureDatabases = [ "kisa" ];
    ensureUsers = [
      {
        name = "kisa";
        ensurePermissions = {
          "kisa.*" = "ALL PRIVILEGES";
        };
      }
    ];
  };
}
