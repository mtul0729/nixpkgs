{
  lib,
  stdenvNoCC,
  fetchurl,
  versionCheckHook,
  writableTmpDirAsHomeHook,
}:

let
  platforms = {
    x86_64-linux = "x86_64-unknown-linux-musl";
    aarch64-linux = "aarch64-unknown-linux-musl";
    aarch64-darwin = "aarch64-apple-darwin";
    x86_64-darwin = "x86_64-apple-darwin";
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "ntn";
  version = "0.23.38";

  src = finalAttrs.passthru.sources.${stdenvNoCC.hostPlatform.system};
  sourceRoot = "${finalAttrs.pname}-${
    finalAttrs.passthru.platforms.${stdenvNoCC.hostPlatform.system}
  }";

  strictDeps = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 ntn $out/bin/ntn
    install -Dm644 LICENSE.md $out/share/doc/ntn/LICENSE.md
    install -Dm644 README.md $out/share/doc/ntn/README.md

    runHook postInstall
  '';

  doInstallCheck = stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform;
  nativeInstallCheckInputs = [
    writableTmpDirAsHomeHook
    versionCheckHook
  ];
  versionCheckProgram = "${placeholder "out"}/bin/ntn";
  versionCheckProgramArg = "--version";
  versionCheckKeepEnvironment = [ "HOME" ];

  passthru = {
    inherit platforms;
    sources = lib.mapAttrs (
      system: platform:
      fetchurl {
        url = "https://ntn.dev/releases/v${finalAttrs.version}/ntn-${platform}.tar.gz";
        hash =
          {
            x86_64-linux = "sha256-cegvmqIaR3rJufGotF9qE62CrnzYe5tVzD8JVcRHfEo=";
            aarch64-linux = "sha256-BIMewmfBETqGU+4uJl1jttMa5mC2cNfS0++t/XSligI=";
            aarch64-darwin = "sha256-u18omKJca4kHPA4kCKYM0jYCbxUPFdZPSiKfUe3zX1I=";
            x86_64-darwin = "sha256-JpJCKFTe8a6RqcMnSo0WgqhIhOVtWR//ThYllY+QFoc=";
          }
          .${system};
      }
    ) platforms;
    updateScript = ./update.sh;
  };

  meta = {
    description = "Command-line interface for Notion";
    homepage = "https://ntn.dev";
    downloadPage = "https://ntn.dev";
    license = lib.licenses.mit;
    mainProgram = "ntn";
    platforms = builtins.attrNames platforms;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
})
