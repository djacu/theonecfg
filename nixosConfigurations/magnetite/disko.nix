{
  disko.devices.disk.main = {
    type = "disk";

    # DigitalOcean's virtio disks carry no serial, so /dev/disk/by-id is
    # empty on a droplet and by-path is the only stable handle. This is the
    # 25 G disk. /dev/vdb, at 0000:00:07.0, is the cloud-init volume and
    # not a disk.
    device = "/dev/disk/by-path/virtio-pci-0000:00:06.0";

    content = {
      type = "gpt";
      partitions = {
        # GRUB's core image on a GPT disk that boots with BIOS. EF02 is the
        # BIOS boot partition type. It holds no filesystem.
        boot = {
          size = "1M";
          type = "EF02";
          priority = 1;
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
