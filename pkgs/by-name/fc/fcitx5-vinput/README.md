# fcitx5-vinput

This directory came from nixpkgs PR
[#576811](https://github.com/NixOS/nixpkgs/pull/576811) (`fcitx5-vinput: init
at 2.4.2`), merged on 2026-12-01. The branch is currently at 3.0.1 and carries
the changes proposed in PR
[#602165](https://github.com/NixOS/nixpkgs/pull/602165). This README is the
fork-only documentation and can be dropped when the branch is reset to
upstream.

## Audio backend since 2.5.0

Upstream `main` dropped the native PipeWire capture backend and the `wpctl`
output-ducking call in favour of a single libpulse client (issue `#796`, PR
`#801`). It is not a step away from PipeWire: `libpulse` speaks the PulseAudio
protocol to `pipewire-pulse`, PipeWire's own drop-in server, which translates
to the PipeWire graph. One client then covers both PulseAudio desktops and
PipeWire ones, at the cost of the PulseAudio module surface (`module-*`,
tunnels) and of hosts running bare PipeWire without the compat socket.

The reason is the target environment: Kylin V10 SP1, UOS V20, Deepin 20.9 and
Debian 11 ship only PulseAudio, and the native path was already broken on
PipeWire 0.3.48 (issue `#169`). A runtime fallback was rejected because a
Wayland session with screen sharing runs an empty `pipewire` daemon with no
audio nodes, so a successful `pw_context_connect` enumerates zero devices and
detection cannot fall back.

`v2.5.0` is the first release with that change: it links `libpulseaudio` from
`buildInputs`, and `pipewire`, `openssl`, `cli11` and `nlohmann_json` are gone
(upstream's `flake.nix` uses `libpulseaudio`; `cmake/Dependencies.cmake` asks
pkg-config for `libpulse`).

## Qt translation tools

Both upstream's flake and this package include `qt6.qttools`, so this is not a
packaging difference. CMake only generates and installs `zh_CN.qm` when Qt
Linguist tools or `lrelease` are found; without either it warns and omits the
translation, so the GUI silently falls back to English. Arch, Fedora and
openSUSE packaging also include the Qt translation tools.

## Packaging compared with upstream 3.0.1

Checked against upstream tag `v3.0.1`
(`72865a6daedecf8f9151669d7696fb22ff97eaae`). The Nixpkgs package deliberately
does not copy the upstream flake verbatim:

- `VINPUT_RUNTIME_MODE=system` links sherpa-onnx and onnxruntime from nixpkgs.
  Upstream's flake leaves the CMake default `bundled`, which copies the runtime
  libraries into the output.
- The wrapper adds only Python 3 and `libopus`. Upstream's flake also exports
  `libevdev`, `openssl`, `systemdLibs` and three `VINPUT_*_PATH` variables. At
  3.0.1 the source does not read the three variables or load `libevdev`/`openssl`
  directly; the other linked libraries use the package RPATH.
- Upstream also builds IBus and separate lite attributes. This package exposes
  `fcitx5-vinput` and parameterizes local ASR with `enableLocalAsr`; it does not
  expose separate lite or IBus attributes.

The remaining flag differences do not change this package: Nixpkgs' CMake hook
sets `BUILD_TESTING=OFF` when `doCheck` is unset, and CMake's relative udev
install path resolves to `$out/lib/udev/rules.d`.

## D-Bus service definition

Upstream 3.0.1 does not have a single declaration for the
`org.vinput.Daemon` service name. It is repeated in
`src/common/dbus/dbus_interface.h`, the systemd and D-Bus activation
templates, and derived filenames. Adding the same value to this package's
`passthru` for a Home Manager service module would therefore add another copy,
not create a source of truth.

The fetched source and build output are not available during Nix evaluation
without IFD, and parsing source text or generated files to recover the name
would make an implementation detail a package interface. Whether Vinput
should declare the name once and generate the runtime constant, activation
file, and unit definition from it is deferred. Do not add a package-provided
service module for this package until then.
