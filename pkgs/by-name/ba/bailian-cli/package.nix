{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchPnpmDeps,
  nodejs,
  pnpm_10,
  pnpmConfigHook,
  makeWrapper,
  versionCheckHook,
  nix-update-script,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "bailian-cli";
  version = "2.28.0";

  strictDeps = true;
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "modelstudioai";
    repo = "cli";
    tag = "v${finalAttrs.version}";
    hash = "sha256-pYKfBhQIwRVwKtVdO8kdfUMT9hUouKKadeAZeslnwcQ=";
  };

  pnpmWorkspaces = [ "bailian-cli..." ];
  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs)
      pname
      version
      src
      pnpmWorkspaces
      ;
    pnpm = pnpm_10;
    fetcherVersion = 5;
    hash = "sha256-MRvxMhhnLYE9yx4vBuMx94aXB2CTruZuhb81aae3L+M=";
  };

  nativeBuildInputs = [
    nodejs
    pnpm_10
    pnpmConfigHook
    makeWrapper
  ];

  buildInputs = [ nodejs ];

  buildPhase = ''
    runHook preBuild
    pnpm --recursive --filter "bailian-cli..." run build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    rm -rf node_modules packages/*/node_modules
    pnpm install \
      --offline \
      --prod \
      --ignore-scripts \
      --frozen-lockfile \
      --filter="bailian-cli..."
    # The selected packages have a dev-only workspace dependency on e2e, which
    # pnpm still records in its hoisted virtual-store links.
    rm node_modules/.pnpm/node_modules/e2e
    find node_modules packages/*/node_modules -xtype l -delete

    mkdir -p $out/lib/bailian-cli/packages
    cp -r node_modules $out/lib/bailian-cli/
    for pkg in cli commands core runtime; do
      mkdir -p $out/lib/bailian-cli/packages/$pkg
      cp -r packages/$pkg/{package.json,dist,node_modules} \
        $out/lib/bailian-cli/packages/$pkg/
    done

    # Workspace packages expose source files during development and switch to
    # their built entry points only in the published package metadata.
    for pkg in cli commands core runtime; do
      manifest="$out/lib/bailian-cli/packages/$pkg/package.json"
      ${lib.getExe nodejs} -e '
        const fs = require("node:fs");
        const path = process.argv[1];
        const manifest = JSON.parse(fs.readFileSync(path, "utf8"));
        if (!manifest.publishConfig?.exports) process.exit(1);
        manifest.exports = manifest.publishConfig.exports;
        fs.writeFileSync(path, JSON.stringify(manifest, null, 2) + "\n");
      ' "$manifest"
    done

    makeWrapper ${lib.getExe nodejs} $out/bin/bl \
      --add-flags $out/lib/bailian-cli/packages/cli/dist/bailian.mjs
    ln -s bl $out/bin/bailian

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "--version";

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "CLI for Alibaba Cloud Model Studio";
    homepage = "https://bailian.console.aliyun.com/cli";
    changelog = "https://github.com/modelstudioai/cli/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.asl20;
    mainProgram = "bl";
    inherit (nodejs.meta) platforms;
  };
})
