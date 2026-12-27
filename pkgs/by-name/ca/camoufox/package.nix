{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  patchelf,
  zstd,
  alsa-lib,
  at-spi2-atk,
  cairo,
  dbus,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  glibc,
  libx11,
  libxcb,
  libxcomposite,
  libxcursor,
  libxdamage,
  libxext,
  libxfixes,
  libxi,
  libxrandr,
  libxrender,
  pango,
  writeShellScript,
  curl,
  jq,
  common-updater-scripts,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "camoufox";
  version = "159.0-beta.44-stealth.2";

  src = fetchurl {
    url = "https://github.com/Mag1cFall/camoufox/releases/download/v${finalAttrs.version}/camoufox-${finalAttrs.version}-lin.x86_64.tar.zst";
    hash = "sha256-WyTvrh98+7xRQLK+0dinl9aL7YOw4zbrHxlKAzeEtj4=";
  };

  strictDeps = true;

  nativeBuildInputs = [
    makeWrapper
    patchelf
    zstd
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    cairo
    dbus
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libx11
    libxcb
    libxcomposite
    libxcursor
    libxdamage
    libxext
    libxfixes
    libxi
    libxrandr
    libxrender
    pango
    stdenv.cc.cc.lib
  ];

  dontConfigure = true;
  dontBuild = true;
  dontUnpack = true;

  # patchelf rewrites Firefox's shared libraries into a build that crashes while loading XPCOM.
  # Change only the executable interpreters and supply Nix libraries through the launch wrapper.
  dontPatchELF = true;
  dontStrip = true;

  runtimeLibraryPath = lib.makeLibraryPath (
    finalAttrs.buildInputs
    ++ [
      glibc
    ]
  );

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/camoufox" "$out/bin"
    tar --use-compress-program=${lib.getExe zstd} -xf "${finalAttrs.src}" -C "$out/lib/camoufox"

    for executable in camoufox camoufox-bin gfxtest; do
      patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} "$out/lib/camoufox/$executable"
    done

    mv "$out/lib/camoufox/camoufox-bin" "$out/lib/camoufox/camoufox-real"
    makeWrapper "$out/lib/camoufox/camoufox-real" "$out/lib/camoufox/camoufox-bin" \
      --prefix LD_LIBRARY_PATH : "${finalAttrs.runtimeLibraryPath}"
    ln -s "$out/lib/camoufox/camoufox-bin" "$out/bin/camoufox"

    runHook postInstall
  '';

  passthru.updateScript = writeShellScript "update-camoufox" ''
    set -o errexit
    set -o pipefail
    export PATH="${
      lib.makeBinPath [
        curl
        jq
        common-updater-scripts
      ]
    }"

    curlArgs=(--fail --silent --show-error)
    token="''${GITHUB_TOKEN:-''${GH_TOKEN:-}}"
    if [ -n "$token" ]; then
      curlArgs+=(-H "Authorization: Bearer $token")
    fi

    newVersion=$(
      curl "''${curlArgs[@]}" 'https://api.github.com/repos/Mag1cFall/camoufox/releases?per_page=100' |
        jq --raw-output --exit-status '
          [ .[]
            | select(any(.assets[]; .name | test("^camoufox-.*-lin\\.x86_64\\.tar\\.zst$")))
          ][0].tag_name
          | ltrimstr("v")
        '
    )

    if [[ "${finalAttrs.version}" = "$newVersion" ]]; then
      echo "Camoufox is already up to date."
      exit 0
    fi

    update-source-version "camoufox" "$newVersion"
  '';

  meta = {
    description = "Stealth-patched Firefox build for use with AIStudio2API";
    homepage = "https://github.com/Mag1cFall/camoufox";
    changelog = "https://github.com/Mag1cFall/camoufox/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mpl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "camoufox";
    platforms = [ "x86_64-linux" ];
  };
})
