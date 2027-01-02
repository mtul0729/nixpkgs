{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  buildGoModule,
  replaceVars,
  pandoc,
  nodejs,
  pnpm_12,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpmBuildHook,
  python3,
  onnxruntime,
}:

let
  inherit (stdenv.hostPlatform) isLinux system;

  pnpm = pnpm_12;

  serverPlatforms = [
    "x86_64-linux"
    "aarch64-linux"
  ];

  # Where prepare-ocr.py expects the runtime library, per platform.
  ocrTarget =
    {
      "x86_64-linux" = "linux-amd64";
      "aarch64-linux" = "linux-arm64";
    }
    .${system} or (throw "Unsupported platform: ${system}");

  pins = lib.importJSON ./pins.json;
  pname = "siyuan";
  inherit (pins) version;

  src = fetchFromGitHub {
    owner = "siyuan-note";
    repo = "siyuan";
    tag = "v${version}";
    hash = pins.src;
  };

  kernel = buildGoModule {
    name = "${pname}-${version}-kernel";
    inherit src;
    sourceRoot = "${src.name}/kernel";
    vendorHash = pins.vendorHash;

    patches = [
      (replaceVars ./set-pandoc-path.patch {
        pandoc_path = lib.getExe pandoc;
      })
      ./unlock-local-features-kernel.patch
      ./local-host-without-port.patch
    ];

    # Set flags and tags as per upstream's Dockerfile.
    ldflags = [
      "-s"
      "-X 'github.com/siyuan-note/siyuan/kernel/util.Mode=prod'"
    ];
    tags = [
      "fts5"
      "sqlcipher"
    ]
    ++ lib.optionals isLinux [
      # The Nix kernel is dynamically linked, so it can load onnxruntime.
      "ocr_inprocess"
    ];

    # `./...` also builds apigen and harmony, ~180 MiB of unused binaries.
    subPackages = [ "." ];

    env.CGO_ENABLED = "1";

    # Many upstream tests need the system MIME table, fonts or model.Conf;
    # run them as passthru.tests.kernel instead.
    doCheck = false;
  };

  # Keep the upstream package name here so dependency names and derivation
  # inputs stay compatible with previously cached server outputs.
  pnpmDeps = fetchPnpmDeps {
    inherit pname version src;
    sourceRoot = "${src.name}/app";
    inherit pnpm;
    fetcherVersion = 5;
    hash = pins.pnpmDeps;
  };

  # Upstream's beforePack hook downloads the OCR models, which the sandbox
  # cannot do. pins.json points at a copy of upstream's
  # scripts/ocr-assets.json, refreshed by update.sh.
  ocrManifest = builtins.fromJSON (builtins.readFile (./. + "/${pins.ocrAssets}"));

  # Model data only (onnx weights and yml); nothing here is executed.
  ocrModels = map (entry: {
    path = entry.path;
    file = fetchurl {
      url = entry.url;
      sha256 = entry.sha256;
    };
  }) ocrManifest.models;

  # Place the models where prepare-ocr.py checks them against the manifest.
  ocrModelCopies = lib.concatMapStringsSep "\n" (model: ''
    mkdir -p "$(dirname "stage/ocr/models/${model.path}")"
    cp -f ${model.file} "stage/ocr/models/${model.path}"
  '') ocrModels;

  ocrSetup = ''
    # prepare-ocr.py locates its manifest and staging directory relative to
    # the repository root, and expects a writable tree. Mirror the parts it
    # needs, run it here, and make the hook a no-op.
    mkdir -p ocr-layout/scripts
    cp ${src}/scripts/prepare-ocr.py ocr-layout/scripts/
    cp ${./. + "/${pins.ocrAssets}"} ocr-layout/scripts/ocr-assets.json
    ln -s "$PWD" ocr-layout/app

    ${ocrModelCopies}
    python3 ocr-layout/scripts/prepare-ocr.py

    mkdir -p stage/ocr/runtime/${ocrTarget}

    # Staged here because the server serves this directory directly.
    ortName="libonnxruntime.${if isLinux then "so" else "dylib"}"
    ortLib=${lib.getLib onnxruntime}/lib/$ortName
    test -e "$ortLib" || {
      echo "onnxruntime library missing: $ortLib"
      exit 1
    }
    ln -sfn "$ortLib" "stage/ocr/runtime/${ocrTarget}/$ortName"

    cat > scripts/beforePack.js <<'OCR_EOF'
    // OCR resources were staged in postConfigure.
    module.exports = async function beforePack() {};
    OCR_EOF
  '';

  serverUi = stdenv.mkDerivation {
    pname = "siyuan-server-ui";
    inherit version src pnpmDeps;

    sourceRoot = "${src.name}/app";
    patches = [ ./hide-account-entry.patch ];
    env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";

    nativeBuildInputs = [
      nodejs
      pnpmConfigHook
      pnpm
      pnpmBuildHook
      python3
    ];

    postConfigure = ocrSetup;
    postBuild = "node scripts/trimChangelogs.js";

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/siyuan
      mv stage appearance guide $out/lib/siyuan/
      if [ -d changelogs ]; then
        mv changelogs $out/lib/siyuan/
      fi
      runHook postInstall
    '';

    meta = {
      description = "SiYuan server web assets";
      homepage = "https://b3log.org/siyuan/";
      license = lib.licenses.agpl3Plus;
      maintainers = with lib.maintainers; [
        tomasajt
        ltrump
        myul
      ];
      platforms = serverPlatforms;
    };
  };
in
stdenv.mkDerivation {
  pname = "siyuan-server";
  inherit version;
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/lib/siyuan
    cp -a ${serverUi}/lib/siyuan/. $out/lib/siyuan/
    chmod -R u+w $out/lib/siyuan
    ln -s ${kernel}/bin/kernel $out/bin/siyuan-kernel
    # Copying avoids a runtime dependency on the 343 MiB source tree.
    cp -a ${src}/app/pandoc/pandoc-resources $out/lib/siyuan/pandoc-resources
    runHook postInstall
  '';

  passthru = {
    inherit kernel pnpmDeps;
    ui = serverUi;

    # Updates the version, hashes and OCR manifest; see update.sh.
    updateScript = ./update.sh;

    # The kernel tests do not pass in the sandbox; keep them runnable
    # separately.
    tests.kernel = kernel.overrideAttrs {
      pname = "${pname}-kernel-test";
      doCheck = true;
      checkPhase = ''
        runHook preCheck
        go test -vet=off -tags=fts5,sqlcipher${lib.optionalString isLinux ",ocr_inprocess"} ./...
        runHook postCheck
      '';
      installPhase = "touch $out";
    };
  };

  meta = {
    description = "SiYuan note server";
    homepage = "https://b3log.org/siyuan/";
    license = lib.licenses.agpl3Plus;
    mainProgram = "siyuan-kernel";
    maintainers = with lib.maintainers; [
      tomasajt
      ltrump
      myul
    ];
    platforms = serverPlatforms;
  };
}
