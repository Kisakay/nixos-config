{ pkgs, ... }:

# KisaVM node: this PC hosts VMs for the panel on h (https://m.v.bzh).
#
# The panel drives libvirt remotely, as kisakay, through
# qemu+ssh://kisakay@10.8.0.10/system. The panel generates one SSH key per
# node it adds (/var/lib/kisavm/ssh/hv-<id>.pub on h, comment
# kisavm-<node name>): if the node is re-created, the key below changes.
# h reaches this PC only through wg-home, where it shows up as 192.168.10.1.
#
# Node in the panel (admin, Nodes): Node-02, URI
# qemu+ssh://kisakay@10.8.0.10/system, SSH kisakay@10.8.0.10, pool default.
#
# Storage pools and the NAT network are libvirt state, not NixOS config:
# create them once after the first switch:
#   virsh pool-define-as isos dir --target /var/lib/libvirt/isos
#   for p in default isos; do virsh pool-start $p; virsh pool-autostart $p; done
#   virsh net-start default; virsh net-autostart default
#
# VNC consoles of the VMs listen on 0.0.0.0 without a password: the
# `inet kisavm_guard` table below lets only the panel reach them. The NixOS
# firewall is off on this host (networking.nix).

let
  System = import ../../../hosts/computer/username.nix;

  nft = "${pkgs.nftables}/bin/nft";

  rules = pkgs.writeText "kisavm-guard.nft" ''
    table inet kisavm_guard
    delete table inet kisavm_guard

    table inet kisavm_guard {
      chain input {
        type filter hook input priority filter; policy accept;
        iifname "lo" accept
        iifname "wg-home" ip saddr 192.168.10.1 accept
        tcp dport 5900-6099 drop
      }
    }
  '';
in
{
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_kvm;
      swtpm.enable = true; # Windows guests (TPM 2.0)
    };
  };

  environment.systemPackages = [
    pkgs.libvirt
    pkgs.qemu_kvm
  ];

  # virsh as kisakay talks to qemu:///system, where the panel's VMs live.
  environment.variables.LIBVIRT_DEFAULT_URI = "qemu:///system";

  users.users.${System.Username} = {
    extraGroups = [
      "libvirtd"
      "kvm"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGEkDvp5HKmO1bme2d7pERG3L6eEvmyjRQpsjB5fk9s4 kisavm-Node-02"
    ];
  };

  # The panel (as kisakay) drops cloud images in images/ and backups in backups/.
  systemd.tmpfiles.rules = [
    "d /var/lib/libvirt/images 0775 ${System.Username} libvirtd -"
    "d /var/lib/libvirt/isos 0775 root libvirtd -"
    "d /var/lib/libvirt/backups 0775 ${System.Username} libvirtd -"
  ];

  systemd.services.kisavm-guard = {
    description = "VM consoles reachable only from the KisaVM panel";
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
      ExecStop = "${nft} delete table inet kisavm_guard";
    };
  };
}
