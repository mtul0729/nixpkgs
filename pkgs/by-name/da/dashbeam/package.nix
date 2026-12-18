{
  lib,
  fetchFromGitHub,
  rustPlatform,
  cargo-tauri,
  pkg-config,
  wrapGAppsHook3,
  nodejs_22,
  pnpm_10,
  fetchPnpmDeps,
  pnpmConfigHook,
  jq,
  gtk3,
  webkitgtk_4_1,
  libsoup_3,
  glib-networking,
  openssl,
  aws-lc,
  libayatana-appindicator,
  librsvg,
  dbus,
  gdk-pixbuf,
  at-spi2-atk,
  nix-update-script,
  symlinkJoin,
}:

let
  version = "0.7.3-unstable-2026-12-18";

  src = fetchFromGitHub {
    owner = "tonyantony300";
    repo = "dashbeam";
    rev = "df915f46d65a668fdbde8f0a286ebff3675d72ea";
    hash = "sha256-X47dY8VRoAJIVjvXDKXY6g38meNLDhL0VMCYv3XG+tM=";
  };

  # Temporary source: PR #397 on feat/agent-cli-mcp, based on main at
  # 455364de67cb5773a86d68d5c0c18cef64a275e2. Pin src.rev to a commit and let
  # the updater follow the branch only while the PR remains open and active.
  # When the PR is merged or a release contains the CLI, switch to main or the
  # release. If it is closed without merging, stop updates and decide whether to
  # wait, drop the feature, or carry a maintainable patch.

  commonMeta = {
    description = "P2P file transfer with NAT hole punching, built on iroh";
    longDescription = ''
      Includes the `dashbeam` CLI and MCP server and the `dashbeam-gui` desktop
      app. Nearby device discovery uses mDNS on UDP port 5353. On NixOS, allow
      it with `networking.firewall.allowedUDPPorts = [ 5353 ];` if nearby
      devices cannot see each other. Manual tickets, paired devices and relay
      connections do not depend on mDNS.
    '';
    homepage = "https://github.com/tonyantony300/dashbeam";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ myul ];
    platforms = lib.platforms.linux;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
  };

  dashbeam-gui = rustPlatform.buildRustPackage (finalAttrs: {
    pname = "dashbeam-gui";
    inherit version src;

    __structuredAttrs = true;

    # The Cargo workspace lives in src-tauri/; engine/ is a path dependency of it.
    # cargo-tauri.hook only points CARGO_TARGET_DIR at ./target when this is set,
    # and its install step reads $targetDir/bundle/deb/*/data/usr -- without it the
    # artifacts land in src-tauri/target and that glob matches nothing.
    cargoRoot = "src-tauri";
    buildAndTestSubdir = finalAttrs.cargoRoot;
    cargoHash = "sha256-5DpqEmx3xZ4cxwcnWwOtItr3zYJgkRFVu/T54zlKF6w=";

    pnpmDeps = fetchPnpmDeps {
      inherit (finalAttrs) pname version src;
      pnpm = pnpm_10;
      fetcherVersion = 4;
      hash = "sha256-aZm/RYtr38pA/O50wF8+W0wQoxTkix7r/dK4Y3zQ4gU=";
    };

    nativeBuildInputs = [
      cargo-tauri.hook
      pkg-config
      wrapGAppsHook3
      nodejs_22
      pnpm_10
      pnpmConfigHook
      jq
    ];

    buildInputs = [
      gtk3
      webkitgtk_4_1
      libsoup_3
      glib-networking # TLS inside the webview
      # rustPlatform.cargoSetupHook forces aws-lc-sys onto the system AWS-LC;
      # without this the build script probes OpenSSL first and gives up.
      aws-lc
      openssl # reqwest, via default-tls
      libayatana-appindicator # tray-icon feature
      librsvg
      dbus # tray and notifications
      gdk-pixbuf
      at-spi2-atk
    ];

    postPatch = ''
      # Upstream's beforeBuildCommand also runs `pnpm run build:wasm`, which compiles
      # the wasm-bridge crate for wasm32 and requires wasm-bindgen. That bridge only
      # serves the browser build: vite.config.ts aliases `wasm-bridge-engine` to
      # frontend/src/wasm/wasm-bridge-stub.ts unless the mode is `web`. Skip it.
      #
      # The updater must not reach upstream. Emptying the endpoint list keeps the
      # plugin's config deserialisable (removing the key entirely makes the plugin
      # panic at startup) while leaving it with nowhere to download from — its
      # self-update would write into the store, which cannot work.
      jq '
        .build.beforeBuildCommand = "pnpm run build"
        | .plugins.updater.endpoints = []
        | .bundle.createUpdaterArtifacts = false
      ' src-tauri/tauri.conf.json > tauri.conf.json.tmp
      mv tauri.conf.json.tmp src-tauri/tauri.conf.json
    '';

    # libappindicator-sys dlopen()s libayatana-appindicator3.so.1 when the tray is
    # set up, so the library never shows up in DT_NEEDED and no RPATH is generated
    # for it. Without it the binary panics right after the window is created; the
    # wrapper puts the directory on LD_LIBRARY_PATH, which dlopen() always honours.
    preFixup = ''
      gappsWrapperArgs+=(--suffix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ libayatana-appindicator ]}")
    '';

    # cargo-tauri.hook installs $targetDir/bundle/deb/*/data/usr into $out itself.
    # The desktop app must not take the standard command from the CLI.
    postInstall = ''
      if [ -e $out/bin/DashBeam ]; then
        mv $out/bin/DashBeam $out/bin/dashbeam-gui
      fi
      if [ -e $out/share/applications/DashBeam.desktop ]; then
        substituteInPlace $out/share/applications/DashBeam.desktop \
          --replace-fail "Exec=DashBeam" "Exec=dashbeam-gui" \
          --replace-fail "Icon=DashBeam" "Icon=dashbeam"
        mv $out/share/applications/DashBeam.desktop $out/share/applications/dashbeam.desktop
      fi
      for dir in $out/share/icons/hicolor/*/apps; do
        if [ -e "$dir/DashBeam.png" ]; then
          mv "$dir/DashBeam.png" "$dir/dashbeam.png"
        fi
      done
    '';

    # The test suite starts real child processes and dials real iroh relays.
    doCheck = false;

    meta = commonMeta // {
      mainProgram = "dashbeam-gui";
    };
  });

  dashbeam-cli = rustPlatform.buildRustPackage {
    pname = "dashbeam-cli";
    inherit version src;

    cargoRoot = "engine";
    buildAndTestSubdir = "engine";
    cargoBuildFlags = [
      "--package"
      "dashbeam-cli"
    ];
    cargoHash = "sha256-YZHEaRWpT9oGMcagiwLbunkATGmJkAAkgQDDc7b8tDs=";

    doCheck = false;

    meta = commonMeta // {
      mainProgram = "dashbeam";
    };
  };
in
symlinkJoin {
  pname = "dashbeam";
  inherit version src;
  paths = [
    dashbeam-cli
    dashbeam-gui
  ];
  passthru = {
    cli = dashbeam-cli;
    gui = dashbeam-gui;
    updateScript = nix-update-script {
      extraArgs = [
        "--version=branch=feat/agent-cli-mcp"
        "--version-regex=v?([0-9].*)"
        "--subpackage"
        "cli"
        "--subpackage"
        "gui"
      ];
    };
  };
  meta = commonMeta // {
    mainProgram = "dashbeam";
  };
}
