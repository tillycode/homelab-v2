{
  services.fail2ban = {
    enable = true;
    banaction = "nftables-multiport[blocktype=drop]";
    banaction-allports = "nftables-allports[blocktype=drop]";
  };

  preservation.preserveAt.default.directories = [
    {
      directory = "/var/lib/fail2ban";
    }
  ];
}
