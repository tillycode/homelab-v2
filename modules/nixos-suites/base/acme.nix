{
  nixosSuites.base =
    { lib, config, ... }:
    let
      user = config.users.users.acme;
    in
    {
      security.acme = {
        acceptTerms = true;
        defaults.email = "me@szp.io";
      };

      persistence.directories = lib.mkIf (config.security.acme.certs != { }) [
        {
          directory = user.home;
          user = user.name;
          group = user.group;
          mode = user.homeMode;
        }
      ];
    };
}
