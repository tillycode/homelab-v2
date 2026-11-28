{
  services.openssh.enable = true;
  services.openssh.settings.X11Forwarding = true;
  services.openssh.hostKeys = [
    {
      path = "/etc/ssh/ssh_host_ed25519_key";
      type = "ed25519";
    }
    # Note nixpkgs also adds mldsa44-ed25519. May need further consideration on adding this.
  ];

  services.openssh.extraConfig = ''
    ClientAliveInterval 60
    ClientAliveCountMax 2
    StreamLocalBindUnlink yes
  '';

  users.users.root.openssh.authorizedKeys.keys = [
    # stored in OpenPGP in Yubikey 5 NFC 19795283, for emergency recovery
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAamaMcCAc7DhTJjDqBwXTWhewX0OI8vAuXLvc17yqK/"
    # stored in FIDO2 in Security Key C NFC, for daily use
    "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIHwanVjOa4x/coAKFVaihoR794RX6bf2dHerwV6cN2cBAAAABHNzaDo="
  ];

  preservation.preserveAt.default.files = [
    {
      file = "/etc/ssh/ssh_host_ed25519_key";
      how = "symlink";
      configureParent = true;
    }
  ];
}
