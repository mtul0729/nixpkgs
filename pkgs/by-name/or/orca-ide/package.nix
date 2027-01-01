{
  lib,
  bintools,
  stdenvNoCC,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  copyDesktopItems,
  makeDesktopItem,
  gobject-introspection,
  python3,
  fetchurl,
  versionCheckHook,

  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  gcc-unwrapped,
  glib,
  gtk3,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libxkbcommon,
  libgbm,
  nspr,
  nss,
  pango,
  systemdLibs,

  libglvnd,
  libsecret,
  libnotify,
  libpulseaudio,
  libayatana-appindicator,
  libxcursor,
  pipewire,
  wayland,

  git,
  coreutils,
  openssh,
  which,
  wl-clipboard,
  xclip,
  xdotool,
  xdg-utils,
  xvfb,
  xvfb-run,

  adwaita-icon-theme,
  gsettings-desktop-schemas,
}:

let
  hashes = builtins.fromJSON (builtins.readFile ./hashes.json);
  version = hashes.version;
  debName =
    {
      x86_64-linux = "orca-ide_${version}_amd64.deb";
      aarch64-linux = "orca-ide_${version}_arm64.deb";
    }
    .${stdenvNoCC.hostPlatform.system}
      or (throw "orca-ide: unsupported system ${stdenvNoCC.hostPlatform.system}");
  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/${debName}";
    hash = hashes.hashes.${stdenvNoCC.hostPlatform.system};
  };

  computerUsePython = python3.withPackages (ps: [ ps.pygobject3 ]);
  runtimeTools = [
    coreutils
    git
    openssh
    python3
    which
    wl-clipboard
    xclip
    xdg-utils
    xdotool
    xvfb
    xvfb-run

    # Antigravity account switching
    glib.bin
    libsecret
  ];
  desktopItem = makeDesktopItem {
    name = "orca-ide";
    desktopName = "Orca";
    genericName = "Agentic Development Environment";
    comment = "Next-gen IDE for parallel agentic development";
    exec = "orca-ide %U";
    icon = "orca-ide";
    categories = [ "Development" ];
    # Orca reports WM_CLASS=orca-ide since stablyai/orca#64034 (1.4.307);
    # StartupWMClass must match it or Wayland docks cannot group the window.
    startupWMClass = "orca-ide";
    mimeTypes = [
      "text/markdown"
      "text/csv"
      "text/tab-separated-values"
      "x-scheme-handler/orca"
    ];
  };
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "orca-ide";
  inherit version src;

  nativeBuildInputs = [
    autoPatchelfHook
    copyDesktopItems
    makeWrapper
    gobject-introspection
    python3
    wrapGAppsHook3
  ];

  buildInputs = [
    adwaita-icon-theme
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    gcc-unwrapped.lib
    glib
    gsettings-desktop-schemas
    gtk3
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxkbcommon
    nspr
    nss
    pango
    systemdLibs
  ];

  # dlopen()ed at runtime, so not discoverable from DT_NEEDED; list them
  # here to put them on the RUNPATH. libglvnd is the exception and goes on the
  # wrapper's LD_LIBRARY_PATH instead: ANGLE's bundled libEGL.so dlopen()s the
  # native libEGL.so.1, and RUNPATH on that object alone does not survive
  # fixup, so without it Chromium falls back to SwiftShader and the WebGL
  # terminal renderer runs on the CPU.
  runtimeDependencies = [
    # The Wayland clipboard helper dlopens GTK for its Xwayland fallback.
    gtk3
    libayatana-appindicator
    libnotify
    libpulseaudio
    libsecret
    libxcursor
    pipewire
    wayland
  ];

  desktopItems = [ desktopItem ];

  unpackPhase = ''
    runHook preUnpack
    ${lib.getExe' bintools "ar"} x $src
    tar xf data.tar.*
    runHook postUnpack
  '';

  installPhase = ''
        runHook preInstall

        # Keep the upstream opt/Orca layout so the bundled libs (libffmpeg.so),
        # resources/, and app.asar.unpacked all resolve relative to the binary.
        mkdir -p $out/lib $out/bin $out/share $out/libexec
        cp -a opt/Orca $out/lib/Orca
        cp -a usr/share/icons $out/share/icons

        # Plasma's panel/desktop are above normal windows in KWin's stacking order;
        # export their shell-surface flags so screenshot occlusion checks ignore them.
	patch -p1 -d $out/lib/Orca/resources/computer-use-linux <<-PATCH_EOF
    --- a/runtime.py
    +++ b/runtime.py
    @@ -949,6 +949,8 @@
                     shown: !window.minimized && !window.hidden && !window.deleted && !window.shade
                         && onCurrentDesktop(window) && onCurrentActivity(window),
                     ownedPopup: window.popupWindow === true || window.transient === true,
    +                shellSurface: window.desktopWindow === true || window.dock === true || window.panel === true
    +                    || window.onScreenDisplay === true || window.notification === true || window.specialWindow === true,
                     client: window.clientGeometry === undefined ? null : rect(window.clientGeometry),
                     buffer: rect(window.bufferGeometry),
                     frame: rect(window.frameGeometry),
    @@ -1230,6 +1232,10 @@
                 continue
             # The app's own menus and dialogs are part of what it shows.
             if other.get("pid") == pid and other.get("ownedPopup") is True:
    +            continue
    +        # Why: Plasma's desktop, panel, OSD and notifications sit above normal
    +        # windows in KWin's stacking order without being a separate window over it.
    +        if other.get("shellSurface") is True and not (str(other.get("captionNormal") or other.get("caption") or "").strip()):
                 continue
             above = other.get("stackingOrder")
             frame = finite_rect(other.get("frame"))
	PATCH_EOF

        # chrome-sandbox needs setuid root, which a store path can never have.
        # Electron falls back to user namespaces, as it does for every other
        # prebuilt Electron app.
        rm -f $out/lib/Orca/chrome-sandbox

        rm -rf $out/lib/Orca/resources/node_modules/@koromix/koffi-linux-*/musl_*

        chmod +x $out/lib/Orca/orca-ide $out/lib/Orca/resources/bin/orca-ide

	cat > "$out/libexec/orca-computer-use.py" <<-PY_EOF
        import os
        import sys
        os.execv("$out/libexec/orca-computer-use-python", ["$out/libexec/orca-computer-use-python", *sys.argv[1:]])
	PY_EOF

        runHook postInstall
  '';

  dontWrapGApps = true;
  # orcad-template/targets holds per-platform daemon builds that Orca uploads to
  # remote hosts and verifies by sha256, so they must stay unpatched and unstripped.
  dontStrip = true;
  dontAutoPatchelf = true;
  autoPatchelfIgnoreMissingDeps = [
    "libc.musl-x86_64.so.1"
    "libc.musl-aarch64.so.1"
  ];
  postFixup = ''
    # Fixup-phase autoPatchelf would change agent-browser-linux-x64's sha256
    # after installPhase, invalidating the orcad template's browserSha256 and
    # forcing `orca-ide serve` to fall back to Electron. Patch the browser first,
    # then apply autoPatchelf to the remaining resources, then update both glibc
    # targets' manifests with the patched digest.
    browserPath="$out/lib/Orca/resources/agent-browser-linux-x64"
    browserDigest=""
    if [[ -f "$browserPath" ]]; then
      auto-patchelf --no-recurse --paths "$browserPath"
      browserDigest=$(sha256sum "$browserPath" | cut -d' ' -f1)
    fi
    autoPatchelf \
      $(find "$out/lib/Orca" -mindepth 1 -maxdepth 1 ! -name resources) \
      $(find "$out/lib/Orca/resources" -mindepth 1 -maxdepth 1 ! -name orcad-template ! -name 'agent-browser-linux-*')
    if [[ -n "$browserDigest" ]]; then
      "${lib.getExe python3}" - "$out/lib/Orca/resources/orcad-template/orcad-template.json" "$browserDigest" <<'PY_EOF'
import json
import sys

manifest_path, browser_digest = sys.argv[1:]
with open(manifest_path) as manifest_file:
    manifest = json.load(manifest_file)
for target in manifest["targets"].values():
    if "browserSha256" in target:
        target["browserSha256"] = browser_digest
with open(manifest_path, "w") as manifest_file:
    json.dump(manifest, manifest_file, separators=(",", ":"))
PY_EOF
    fi

    makeWrapper "${lib.getExe computerUsePython}" "$out/libexec/orca-computer-use-python" \
      "''${gappsWrapperArgs[@]}" \
      --add-flags "$out/lib/Orca/resources/computer-use-linux/runtime.py"

    # The provider override also reaches local daemon copies, without changing
    # their remote-deployment hashes or the Python used by coding agents.
    launcherArgs=(
      "''${gappsWrapperArgs[@]}"
      --prefix XDG_DATA_DIRS : "$XDG_ICON_DIRS"
      --set-default ORCA_COMPUTER_DESKTOP_SCRIPT_PROVIDER_PATH "$out/libexec/orca-computer-use.py"
      --suffix PATH : "${lib.makeBinPath runtimeTools}"
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ libglvnd ]}"
    )
    makeWrapper "$out/lib/Orca/orca-ide" "$out/bin/orca-ide" "''${launcherArgs[@]}"
    wrapProgram "$out/lib/Orca/resources/bin/orca-ide" "''${launcherArgs[@]}"
    ln -s "$out/lib/Orca/resources/bin/orca-ide" "$out/bin/orca"
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgram = "${placeholder "out"}/bin/orca";
  postInstallCheck = ''
    makeWrapper "${lib.getExe computerUsePython}" "$TMPDIR/check-computer-use-python" \
      "''${gappsWrapperArgs[@]}"
    "$TMPDIR/check-computer-use-python" -c '
    import gi
    gi.require_version("Atspi", "2.0")
    gi.require_version("Gdk", "3.0")
    gi.require_version("GdkPixbuf", "2.0")
    from gi.repository import Atspi, Gdk, GdkPixbuf
    '
    "$TMPDIR/check-computer-use-python" -c '
    import importlib.util
    spec = importlib.util.spec_from_file_location("runtime", "${placeholder "out"}/lib/Orca/resources/computer-use-linux/runtime.py")
    runtime = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(runtime)
    bounds = runtime.Rect(0, 0, 2048, 1106.4)
    workspace = [0, 0, 2048, 1952]
    def window(pid, caption, order, frame, shell_surface=False, shown=True):
        return {
            "pid": pid, "caption": caption, "captionNormal": caption,
            "stackingOrder": order, "shown": shown, "ownedPopup": False,
            "shellSurface": shell_surface, "frame": frame,
            "client": frame, "buffer": frame, "screen": [0, 0, 2048, 1152],
        }
    target = window(1831753, "Orca", 4, [0, 0, 2048, 1106.4])
    report = {
        "workspace": workspace, "showingDesktop": False,
        "windows": [
            window(2594, "", 5, [0, 1090, 2048, 62], shell_surface=True),
            window(2594, "", 0, [0, 0, 2048, 1152], shell_surface=True),
            target,
        ],
    }
    assert runtime.kwin_window_rect(report, 1831753, "Orca", bounds)[1] is None
    report["windows"].append(window(2298213, "~/sysadmin", 6, [0, 0, 2048, 1106.4]))
    assert runtime.kwin_window_rect(report, 1831753, "Orca", bounds)[1] == "another window covers part of it"
    '
  '';

  passthru.updateScript = ./update.sh;

  meta = with lib; {
    description = "ADE for working with a fleet of parallel coding agents";
    homepage = "https://onorca.dev";
    changelog = "https://github.com/stablyai/orca/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    mainProgram = "orca-ide";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
