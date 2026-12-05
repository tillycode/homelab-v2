{
  lib,
  config,
  self,
  ...
}:
let
  requestType =
    parentState:
    lib.types.submodule (
      { name, config, ... }:
      let
        state = parentState.children.${name} or { };
      in
      {
        options = {
          prefix = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "The prefix length of the IP assignment.";
          };
          children = lib.mkOption {
            type = lib.types.attrsOf (requestType state);
            visible = "shallow";
            default = { };
            description = "IP assignments.";
          };
          output = lib.mkOption {
            type = lib.types.raw;
            readOnly = true;
            internal = true;
          };
          cidr = lib.mkOption {
            type = lib.types.str;
            readOnly = true;
            description = "The CIDR notation of the IP assignment.";
          };
          ip = lib.mkOption {
            type = lib.types.str;
            readOnly = true;
            description = "The IP address of the assignment.";
          };
        };
        config = {
          output =
            lib.optionalAttrs (config.prefix != null) {
              inherit (config) prefix;
            }
            // lib.optionalAttrs (config.children != { }) {
              children = lib.mapAttrs (name: x: x.output) config.children;
            };
          cidr = state.cidr or (throw "Missing IPAM assignment for ${name}. Run 'lab state apply'.");
          ip = builtins.head (lib.splitString "/" config.cidr);
        };
      }
    );

  cidrType = lib.types.submodule (
    { config, ... }:
    {
      options = {
        startIp = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "The starting IP address of the pool.";
        };
        endIp = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "The ending IP address of the pool.";
        };
        cidr = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "The CIDR notation of the IP address pool.";
        };
        output = lib.mkOption {
          type = lib.types.raw;
          readOnly = true;
          internal = true;
        };
      };

      config.output =
        assert lib.assertMsg (
          (config.startIp == null) == (config.endIp == null)
          && (config.cidr == null) != (config.startIp == null)
        ) "Specify either cidr or both startIp and endIp for an IP pool range";
        if config.cidr != null then { inherit (config) cidr; } else { inherit (config) startIp endIp; };
    }
  );

  stateFile = "${self}/states/ipam.toml";
  rootState = lib.optionalAttrs (builtins.pathExists stateFile) (
    fromTOML (builtins.readFile stateFile)
  );

  poolType = lib.types.submodule (
    { config, name, ... }:
    let
      state = rootState.${name} or { };
    in
    {
      options = {
        type = lib.mkOption {
          type = lib.types.enum [
            "ipv4"
            "ipv6"
          ];
          description = "IP address type.";
        };
        pools = lib.mkOption {
          type = lib.types.listOf (lib.types.coercedTo lib.types.str (cidr: { inherit cidr; }) cidrType);
          default = [ ];
          description = "IP pools.";
        };
        children = lib.mkOption {
          type = lib.types.attrsOf (requestType state);
          default = { };
          description = "IP assignments.";
        };
        output = lib.mkOption {
          type = lib.types.raw;
          readOnly = true;
          internal = true;
        };
      };
      config = {
        output = {
          inherit (config) type;
          pools = lib.map (x: x.output) config.pools;
          children = lib.mapAttrs (name: x: x.output) config.children;
        };
      };
    }
  );

  pythonPackages = ps: [
    ps.click
    ps.pydantic
    ps.tomli-w
  ];
in
{
  options.ipam = lib.mkOption {
    type = lib.types.attrsOf poolType;
    default = { };
    description = "IP pools.";
  };

  config = {
    perSystem = { pkgs, ... }: {
      devshell.python.packages = pythonPackages;
      states."ipam.toml" = { manifest, ... }: {
        description = "IP address assignments";
        manifest = lib.mapAttrs (name: pool: pool.output) config.ipam;
        source =
          pkgs.runCommandLocal "ipam.toml"
            {
              nativeBuildInputs = [
                (pkgs.python3.withPackages pythonPackages)
              ];
              manifest = builtins.toJSON manifest;
              passAsFile = [ "manifest" ];
            }
            ''
              python3 ${toString ./ipam_generator.py} --state ${stateFile} --manifest "$manifestPath" >"$out"
            '';
      };
    };
  };
}
