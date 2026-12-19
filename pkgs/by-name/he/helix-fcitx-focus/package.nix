{
  lib,
  rustPlatform,
  fetchFromGitHub,
  unstableGitUpdater,
}:

rustPlatform.buildRustPackage {
  pname = "helix-fcitx-focus";
  version = "0-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "mtul0729";
    repo = "helix-fcitx-focus";
    rev = "86d04e4d17b576fe4ddb1222e837d55e65ea845d";
    hash = "sha256-oNVUm8tJ4EYvOCrBktd0XvaTS3UqwvyI2L+s1sdpAOk=";
  };

  cargoLock = {
    lockFile = ./Cargo.lock;
    outputHashes = {
      # Must match the steel-core rev in steelix's Cargo.lock: Steel loads this
      # dylib through abi_stable and refuses a mismatched build at runtime.
      "steel-core-0.8.3" = "sha256-o8/8x5B+ZXOBlf3+s74hvN/pDXl0ed2xKyYh9hs5aRI=";
    };
  };

  doCheck = false;

  installPhase = ''
    runHook preInstall

    install -Dm755 "$(find target -name libhelix_fcitx_focus.so -type f | head -n 1)" \
      "$out/lib/libhelix_fcitx_focus.so"
    install -Dm644 cog.scm "$out/share/steel/cogs/helix-fcitx-focus/cog.scm"
    cp -r cogs "$out/share/steel/cogs/helix-fcitx-focus/"

    runHook postInstall
  '';

  passthru.updateScript = unstableGitUpdater { hardcodeZeroVersion = true; };

  meta = {
    description = "Steel plugin that keeps fcitx5 in English outside Helix insert mode";
    homepage = "https://github.com/mtul0729/helix-fcitx-focus";
    license = with lib.licenses; [
      mit
      asl20
    ];
    maintainers = [ lib.maintainers.myul ];
    platforms = lib.platforms.linux;
  };
}
