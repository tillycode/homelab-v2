{
  flake-parts-lib,
  lib,
  flakeLib,
  options,
  self,
  ...
}:
let
  childrenOutput =
    children: lib.map (x: x.output) (lib.sortOn (x: x.order) (lib.attrValues children));
  navType = lib.types.submodule (
    {
      config,
      name,
      options,
      ...
    }:
    let
      title = if config.title != null then config.title else name;
      source = lib.strings.removePrefix "./modules/" (flakeLib.path.relativeToProjectRoot config.source);
      file = lib.pipe (if config.source != null then options.source else options.title) [
        (x: (lib.head x.definitionsWithLocations).file)
        (x: flakeLib.path.relativeToProjectRoot (/. + x))
        (lib.removePrefix "./")
        (lib.removeSuffix ", via option perSystem")
      ];
    in
    {
      options = {
        title = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            The title of this page.
          '';
        };
        source = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = ''
            The source file for this page.
          '';
        };
        children = lib.mkOption {
          type = lib.types.attrsOf navType;
          visible = "shallow";
          default = { };
          description = ''
            Child pages of this section. Each child accepts the same options as a top-level navigation entry.
          '';
        };
        order = lib.mkOption {
          type = lib.types.int;
          default = 0;
          description = ''
            The order of this page relative to its siblings.
          '';
        };

        output = lib.mkOption {
          type = lib.types.raw;
          readOnly = true;
          internal = true;
        };
      };
      config = {
        output = {
          "$el" =
            if config.source == null then
              { "${title}" = childrenOutput config.children; }
            else if config.title == null then
              source
            else
              { "${config.title}" = source; };
          "$comment" = "key=${name} order=${toString config.order} file=${file}";
        };
      };
    }
  );
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { config, pkgs, ... }:
    let
      optionsDoc =
        options:
        pkgs.nixosOptionsDoc {
          inherit options;
          transformOptions =
            opt:
            opt
            // {
              visible = opt.visible && lib.any (lib.hasPrefix "${self.outPath}/") opt.declarations;
              declarations = [ ];
            };
        };
      # MkDocs' Markdown parser reads \<name> in option headings as an HTML tag.
      optionsMarkdown =
        options:
        pkgs.runCommand "options.md" { } ''
          sed '/^## /s/\\</\&lt;/g' ${(optionsDoc options).optionsCommonMark} > "$out"
        '';
    in
    {
      options.mkdocs = {
        nav = lib.mkOption {
          type = lib.types.attrsOf navType;
          default = { };
          description = ''
            The navigation structure of the documentation.
          '';
        };
        generateOptionMarkdowns = lib.mkOption {
          type = lib.types.attrsOf lib.types.raw;
          default = { };
          description = ''
            Generate markdown files for documenting Nix options.
          '';
        };
      };
      config.devshell.files = {
        "mkdocs.yaml".source =
          pkgs.runCommand "mkdocs.yaml"
            {
              value = builtins.toJSON {
                INHERIT = flakeLib.path.relativeToProjectRoot ./mkdocs-base.yaml;
                docs_dir = flakeLib.path.relativeToProjectRoot ../.;
                nav = childrenOutput config.mkdocs.nav;
              };
              passAsFile = [ "value" ];
              nativeBuildInputs = [ pkgs.yq-go ];
            }
            ''
              yq -P -I2 -oy '
                (.. | select(has("$el"))) |= (
                  .["$el"] head_comment = (.["$comment"] // "") |
                  .["$el"]
                )
              ' "$valuePath" > "$out"
            '';

        ".data/options".source = pkgs.linkFarm "options-markdown-doc" (
          lib.mapAttrs (name: optionsMarkdown) config.mkdocs.generateOptionMarkdowns
        );
      };
    }
  );

  config.perSystem = { extendModules, ... }: {
    devshell.python.packages =
      ps: with ps; [
        mkdocs
        mkdocs-material
        pymdown-extensions
      ];

    mkdocs.nav.dev = {
      title = "Development";
      order = 0;
      children = {
        index = {
          order = 0;
          source = ../index.md;
        };
        document = {
          order = 10;
          source = ./README.md;
        };
        reference = {
          title = "Reference";
          order = 1000;
          children = {
            flake-options = {
              order = 0;
              source = ./flake-options.md;
            };
          };
        };
      };
    };

    mkdocs.nav.ops = {
      title = "Operations";
      order = 10;
    };

    mkdocs.generateOptionMarkdowns."flake-options.md" = options // {
      perSystem = (extendModules { prefix = [ "perSystem" ]; }).options;
      # dns.nix supplies the recursive subdomain schema
      zones = options.zones // {
        visible = "shallow";
      };
    };

    mkdocs.generateOptionMarkdowns."example-options.md" = options.nixpkgs;
  };
}
