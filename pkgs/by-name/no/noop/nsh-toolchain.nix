# The NSH toolchain `nsh package` needs: the CLI plus the Linux GTK 4 runtime
# it copies into the bundle. Noop's release workflow pins it through NSH_REF in
# .github/workflows/release.yml; the app and the framework are not released in
# lockstep, so update.sh follows that pin when it bumps noop.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  makeWrapper,
  gtk4,
  pango,
  cairo,
  gdk-pixbuf,
  glib,
  graphene,
  harfbuzz,
  fontconfig,
  gst_all_1,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "nsh";
  version = "0.4.0-unstable-2026-11-08";

  src = fetchFromGitHub {
    owner = "longbridge";
    repo = "nsh";
    rev = "c4c4bf5cec60886b3308034a51eef9c3fbb58c50";
    hash = "sha256-69lSj1OYtWqC2adQMPVG8q20La9KQAvdRCw8frrQhfo=";
  };

  cargoHash = "sha256-C+His20TOx4jAyu5xAUSHXPlSiM6Z+8AsHGpz5Z73aQ=";

  __structuredAttrs = true;
  strictDeps = true;

  # rquickjs enables its `bindgen` feature on native targets.
  nativeBuildInputs = [
    pkg-config
    makeWrapper
    rustPlatform.bindgenHook
  ];

  buildInputs = [
    cairo
    fontconfig
    gdk-pixbuf
    glib
    graphene
    gtk4
    harfbuzz
    pango
    # GTK 4's media support pulls in gstreamer-sys, gstreamer-base-sys,
    # gstreamer-app-sys and gstreamer-audio-sys; the base .pc files live in
    # gst-plugins-base.
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
  ];

  cargoBuildFlags = [
    "--locked"
    "-p"
    "nsh-cli"
  ];

  # The same runtime/features Noop's release workflow builds: JS apps only, no
  # web views, shaders, editor or math, so the runner needs GTK 4 alone.
  postBuild = ''
    cargo build --offline --release --locked \
      --target ${stdenv.hostPlatform.rust.rustcTargetSpec} \
      -p nsh-linux-app --no-default-features --features js
  '';

  installPhase = ''
    runHook preInstall

    # cargoBuildHook passes --target, so artifacts are under the triple.
    install -Dm755 target/${stdenv.hostPlatform.rust.rustcTargetSpec}/release/nsh \
      $out/lib/nsh/bin/nsh
    install -Dm755 target/${stdenv.hostPlatform.rust.rustcTargetSpec}/release/nsh-linux-app \
      $out/lib/nsh/runtime/linux/nsh-linux-app

    # The CLI finds the runtime at ../runtime next to its own path; the wrapper
    # only puts it on PATH.
    makeWrapper $out/lib/nsh/bin/nsh $out/bin/nsh \
      --set NSH_RUNTIME $out/lib/nsh/runtime

    runHook postInstall
  '';

  # The upstream suite needs the platform hosts and a display.
  doCheck = false;

  meta = {
    description = "Native UI framework's build tool and Linux runtime";
    homepage = "https://nsh.dev";
    license = lib.licenses.asl20;
    mainProgram = "nsh";
    platforms = lib.platforms.linux;
  };
})
