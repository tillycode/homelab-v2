{
  inventory.hosts = {
    router = { };
    hasee01 = { };
    hasee02 = { };
    hasee03 = { };
    hgh0 = { };
    desktop = { };
    laptop = { };
    sjc1 = { };
    # To make nixos-anywhere work on lax0, please turn on swapfile before kexec,
    # and manually turn on zramswap and increase
    # writable nix store size before the disko phase.
    #
    #     mount -o remount,size=70% -t tmpfs tmpfs /nix/.rw-store
    #     modprobe zram
    #     zramctl /dev/zram0 --algorithm zstd --size 800000KiB
    #     mkswap -U clear /dev/zram0
    #     swapon --discard --priority 100 /dev/zram0
    #
    lax0 = { };
    hkg0 = { };
    hkg1 = { };
  };

  inventory.tags = {
    desktop = [
      "desktop"
      "laptop"
    ];
  };
}
