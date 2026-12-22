{
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disko.nix
  ];
  config = {
    system.stateVersion = "27.05";

    # DigitalOcean droplets boot with BIOS. disko sets the GRUB device from
    # the EF02 partition, and setting it here as well trips GRUB's
    # duplicate-device assertion.
    boot.loader.grub = {
      enable = true;
      efiSupport = false;
    };

    # net.ifnames=0 keeps the interface named eth0, as the droplet's own
    # image has it. The serial console shows boot output in the
    # DigitalOcean panel.
    boot.kernelParams = [
      "net.ifnames=0"
      "console=tty1"
      "console=ttyS0,115200"
    ];

    # Droplets answer no DHCP. Both addresses are copied from the droplet's
    # netplan: its own public address, and its anchor address. The
    # reserved address, which everything else dials, is not configured on
    # the droplet: DigitalOcean passes its traffic to the anchor address.
    networking.useDHCP = false;
    networking.interfaces.eth0.ipv4.addresses = [
      {
        address = "143.198.102.150";
        prefixLength = 20;
      }
      {
        address = "10.48.0.5";
        prefixLength = 16;
      }
    ];
    networking.defaultGateway = "143.198.96.1";
    networking.nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];

    theonecfg.profiles.common.enable = true;
    # No smart card is ever plugged into a droplet.
    services.pcscd.enable = false;
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };

    users.mutableUsers = false;
    theonecfg.users.djacu.enable = true;
    users.users.djacu.hashedPassword = "$y$j9T$HsZLS5K3Ussv6HQ1waB4D/$YheNUEkDR3l0W21rFjhAcnWdNuouXBSr.OZN3ptT4o3";

    theonecfg.services.sops.enable = true;
    theonecfg.services.nebula = {
      enable = true;
      isLighthouse = true;
    };
    # Traffic for the reserved address arrives at the anchor address, and
    # a reply only leaves as the reserved address when it is sent from
    # there. Listening on every address, Nebula answers from the droplet's
    # own address and no member gets a reply.
    services.nebula.networks.homelab.listen.host = "10.48.0.5";

    # A 25 GB disk, and every deploy adds a system generation.
    nix.gc = {
      automatic = true;
      options = "--delete-older-than 30d";
    };
  };
}
