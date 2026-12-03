{ lib, ... }:
{
  zones.default = {
    _module.args.name = lib.mkForce "szp15.com";

    useOrigin = true;
    TTL = 5 * 60; # 5m

    SOA = {
      adminEmail = "me@szp.io";
      refresh = 10000; # 2h46m40s
      retry = 40 * 60; # 40m
      expire = 7 * 24 * 60 * 60; # 1w
      # note the effective TTL of negative caching is
      #   min(minimum, SOA's TTL)
      minimum = 5 * 60; # 5m
      ttl = 60 * 60; # 1h
      # TODO: serial management
      serial = 2026120302;
    };
  };
}
