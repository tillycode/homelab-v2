{
  lib,
  flakeLib,
  config,
  self,
  ...
}:
let
  inherit (flakeLib) networking;

  leafType =
    parentState:
    lib.types.submodule (
      { name, config, ... }:
      let
        state = (parentState.children or { }).${name} or { };
      in
      {
        options = {
          prefix = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "The prefix length of the IP assignment.";
          };
          children = lib.mkOption {
            type = lib.types.attrsOf (leafType state);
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
          cidr =
            state.cidr
              or (throw "Missing IPAM assignment for ${name}. Run 'lab ipam apply' and add state/ipam.json to Git.");
          ip = builtins.head (lib.splitString "/" config.cidr);
        };
      }
    );

  cidrType = lib.types.submodule (
    { config, ... }:
    let
      _cidr = networking.parseCidr config.cidr;
      cidr =
        assert lib.assertMsg (_cidr.address.equals _cidr.networkAddress)
          "Pool CIDR must start at its network address";
        _cidr;
    in
    {
      options = {
        startIp = lib.mkOption {
          type = lib.types.str;
          description = "The starting IP address of the pool.";
        };
        endIp = lib.mkOption {
          type = lib.types.str;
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

      config = {
        startIp = lib.mkIf (config.cidr != null) (toString cidr.address);
        endIp = lib.mkIf (config.cidr != null) (
          toString (cidr.address.bitOr (cidr.family.mask cidr.prefix).bitNot)
        );
        output = {
          inherit (config) startIp endIp;
        };
      };
    }
  );

  stateFile = "${self}/state/ipam.json";
  rootState = lib.optionalAttrs (builtins.pathExists stateFile) (
    builtins.fromJSON (builtins.readFile stateFile)
  );

  poolType = lib.types.submodule (
    { config, name, ... }:
    let
      state = rootState.${name} or { };
    in
    {
      options = {
        cidrs = lib.mkOption {
          type = lib.types.listOf (lib.types.coercedTo lib.types.str (cidr: { inherit cidr; }) cidrType);
          default = [ ];
          description = "IP pools.";
        };
        children = lib.mkOption {
          type = lib.types.attrsOf (leafType state);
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
          cidrs = lib.map (x: x.output) config.cidrs;
          children = lib.mapAttrs (name: x: x.output) config.children;
        };
      };
    }
  );
in
{
  options.ipam = lib.mkOption {
    type = lib.types.attrsOf poolType;
    default = { };
    description = "IP pools.";
  };

  config = {
    perSystem = {
      devshell.python.packages = ps: [
        (ps.callPackage (
          {
            mkPythonEditablePackage,
            lab-cli,
            pydantic,
          }:
          mkPythonEditablePackage {
            pname = "ipam";
            version = "0.1.0";
            root = "$PRJ_ROOT/${flakeLib.path.relativeToProjectRoot ../.}";
            dependencies = [
              lab-cli
              pydantic
            ];
            entry-points."lab_cli.plugins" = {
              ipam = "ipam";
            };
          }
        ) { })
      ];
    };

    flake.passthru.ipam = lib.mapAttrs (name: pool: pool.output) config.ipam;
  };
}
