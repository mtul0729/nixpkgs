{
  lib,
  rustPlatform,
  fetchFromGitHub,
  unstableGitUpdater,
}:

rustPlatform.buildRustPackage {
  pname = "helix-fcitx-focus";
  version = "0-unstable-2026-12-08";

  src = fetchFromGitHub {
    owner = "mtul0729";
    repo = "helix-fcitx-focus";
    rev = "0fb5ecad923799d2ec4091cc1735202bce41b705";
    hash = "sha256-Vc5r9e1536UTNEd4UxnU2d1vyeqh/TiTexw4fZ6imOo=";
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
