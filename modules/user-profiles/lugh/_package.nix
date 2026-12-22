# copied from https://github.com/igloo22225/lugh/blob/main/package.nix
{
  lib,
  stdenv,
  buildGoModule,
  buildPackages,
  fetchurl,
  coreutils,
  darwin,
  pcsclite,
  pkg-config,
  fetchFromGitHub,
  nix-update-script,
}:

let
  inherit (stdenv.hostPlatform) isDarwin isLinux;
  # Follow upstream until nixpkgs provides Go 1.27.5 (NixOS/nixpkgs#599655).
  # See https://nixpk.gs/pr-tracker.html?pr=599489.
  buildGoModule' =
    assert lib.assertMsg (lib.versionOlder buildPackages.go.version "1.27.5")
      "go has been updated to 1.27.5, remove the override in ${./_package.nix}";
    buildGoModule.override {
      go = buildPackages.go.overrideAttrs {
        version = "1.27.5";
        src = fetchurl {
          url = "https://go.dev/dl/go1.27.5.src.tar.gz";
          hash = "sha256-cri6xmlmaxpycG8HA7q/iTbzFhg6/UzcR5rbKlmzR3k=";
        };
      };
    };
in
buildGoModule' {
  pname = "lugh";
  version = "0-unstable-2026-12-20";
  src = fetchFromGitHub {
    owner = "igloo22225";
    repo = "lugh";
    rev = "4972d3535292fb99fba7cef35f7232a3fd7bb38c88551c695c84d8dd33008038";
    hash = "sha256-L4W/N3LZ6H/8JeOsFlf/t7HJchUyliA9P6I6ZOrVRHc=";
  };

  vendorHash = "sha256-gTSuJi4/2IH4eVhBtNNBNw7iLQRvWPxj0Hkt5S76X3k=";

  subPackages = [ "." ];
  env.CGO_ENABLED = 1;

  nativeBuildInputs = lib.optional isLinux pkg-config;
  buildInputs = lib.optional isLinux pcsclite;

  checkPhase = ''
    runHook preCheck
    go test ./...
    runHook postCheck
  '';

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/lugh/LICENSE"
  ''
  + lib.optionalString isLinux ''
    mkdir -p "$out/lib/systemd/user"
    substitute contrib/systemd/user/lugh.service \
      "$out/lib/systemd/user/lugh.service" \
      --replace-fail 'ExecStart=lugh ' "ExecStart=$out/bin/lugh " \
      --replace-fail 'ExecReload=/bin/kill ' \
        'ExecReload=${coreutils}/bin/kill '
  '';

  # Use the system resolver so hardened runtime library validation accepts
  # it. Sign after fixup, with the same ad-hoc hardened runtime as Makefile.
  darwinDontCodeSign = isDarwin;
  postFixup = lib.optionalString isDarwin ''
    install_name_tool -change "${darwin.libresolv}/lib/libresolv.9.dylib" \
      /usr/lib/libresolv.9.dylib "$out/bin/lugh"
    ${darwin.sigtool}/bin/codesign \
      --force --sign - --options runtime --timestamp=none "$out/bin/lugh"
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/lugh" -help
    runHook postInstallCheck
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--version"
      "branch"
    ];
  };
  meta = {
    description = "SSH agent for PIV-enabled smartcards";
    homepage = "https://github.com/igloo22225/lugh";
    license = lib.licenses.bsd3;
    mainProgram = "lugh";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
}
