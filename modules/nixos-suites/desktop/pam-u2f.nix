{
  nixosSuites.desktop = {
    security.pam = {
      u2f = {
        enable = true;
        settings = {
          origin = "pam://workstation";
          cue = true;
        };
      };
    };
  };
}
