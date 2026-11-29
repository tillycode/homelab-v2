{ lib, inputs, ... }:
{
  nixosSuites.base =
    { config, ... }:
    {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      options.persistence = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
        apply = module: { ... }: { imports = [ module ]; };
        description = ''
          Persistence options.

          It has the same option set of the preservesAt.«name» options.
        '';
      };

      config = lib.mkMerge [
        {
          preservation.enable = true;
          preservation.preserveAt.default.commonMountOptions = [
            "x-gvfs-hide"
            "x-gdu.hide"
          ];
        }
        {
          preservation.preserveAt.default = config.persistence;
        }
      ];
    };
}
