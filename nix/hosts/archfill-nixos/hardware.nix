# Do not copy this file to another host. It was generated on the physical
# NixOS machine and contains disk UUIDs for this installation.
{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usb_storage" "usbhid" "sd_mod" ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-amd" ];
  boot.extraModulePackages = [ ];

  fileSystems."/" = {
    device = "/dev/disk/by-uuid/abb924bb-f690-447d-bda3-d90300066c36";
    fsType = "btrfs";
    options = [ "subvol=@root" "compress=zstd" "ssd" "discard=async" ];
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/7A3C-51E2";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  fileSystems."/home" = {
    device = "/dev/disk/by-uuid/abb924bb-f690-447d-bda3-d90300066c36";
    fsType = "btrfs";
    options = [ "subvol=@home" "compress=zstd" "ssd" "discard=async" ];
  };

  fileSystems."/nix" = {
    device = "/dev/disk/by-uuid/abb924bb-f690-447d-bda3-d90300066c36";
    fsType = "btrfs";
    options = [ "subvol=@nix" "compress=zstd" "ssd" "discard=async" ];
  };

  fileSystems."/tmp" = {
    device = "/dev/disk/by-uuid/abb924bb-f690-447d-bda3-d90300066c36";
    fsType = "btrfs";
    options = [ "subvol=@tmp" "compress=zstd" "ssd" "discard=async" ];
  };

  # LLM モデル置き場 (localllm-strata)。圧縮は @models の property で無効にしている
  fileSystems."/mnt/models" = {
    device = "/dev/disk/by-uuid/abb924bb-f690-447d-bda3-d90300066c36";
    fsType = "btrfs";
    options = [ "subvol=@models" "noatime" "nofail" ];
  };

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
