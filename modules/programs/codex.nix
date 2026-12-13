{ inputs, lib, ... }:
let
  unstable = "${inputs.nixpkgs-unstable.outPath}/pkgs/by-name/co/codex";
in
{
  nixpkgs.overlays = [
    (
      final: prev:
      let
        fetchers = final.callPackage "${unstable}/fetchers.nix" { };
      in
      {
        # I need GPT-6.3 Astra.
        # OpenAI forked rusty_v8. Nixpkgs updates the fetchers accordingly in the unstable channel,
        # but not in the stable channel. Therefore, we get the new fetcher by importing them from
        # nixpkgs unstable.
        codex =
          assert lib.assertMsg (lib.versionOlder prev.codex.version "0.177.1")
            "codex has been updated. Please check if unstable override is necessary";
          (prev.codex.override {
            librusty_v8 = final.callPackage "${unstable}/librusty_v8.nix" {
              inherit (fetchers) fetchLibrustyV8;
            };
            librusty_v8_src_binding = final.callPackage "${unstable}/librusty_v8_src_binding.nix" {
              inherit (fetchers) fetchLibrustyV8SrcBinding;
            };
          }).overrideAttrs
            (oldAttrs: rec {
              version = "0.177.4";
              src = final.fetchFromGitHub {
                owner = "openai";
                repo = "codex";
                rev = buildCommit;
                hash = "sha256-KPYgvk+sJ68urq3E+J/HlvAhv18s21kSCJ0f+z62ABA=";
              };
              buildCommit = "50c90d2e9294930c2a5ee77eb106498f1e2a096e";
              cargoHash = "sha256-VhI0Y14sF+WoMW8TF6tJe1/Km1qcJ0P582tU1Z3zsqs=";
            });
      }
    )
  ];
}
