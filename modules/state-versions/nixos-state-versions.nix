{
  lib,
  config,
  ...
}:
let
  flakeConfig = config;
in
{
  stateVersions.nixos = {
    defaultStateVersion = lib.trivial.release;
    entries = lib.mapAttrs (name: entry: { }) config.hosts;
  };

  suites.nixos.all = { config, ... }: {
    system.stateVersion = flakeConfig.stateVersions.nixos.entries.${config.system.name}.value;
  };
}
