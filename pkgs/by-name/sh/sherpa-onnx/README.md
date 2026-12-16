# sherpa-onnx

The package definition follows `nixos-unstable`. The fork only adds the
generated FetchContent cache updater until upstream maintains that list across
version bumps.

## Fork-only changes

- `package.nix` marks the cache block and sets `updateScript = ./update.sh`.
- `update.sh` runs `nix-update` and regenerates the cache list when the version
  changes.
- `generate-cache.py` regenerates the list between the markers from the
  release's own `cmake/*.cmake` files.

Delete these changes and this file when upstream can update the cache list
alongside the version and source hash.

## Why the list is generated

Upstream pins every CMake FetchContent dependency in its own `cmake/<dep>.cmake`:

```cmake
set(<dep>_URL  "https://...")
set(<dep>_HASH "SHA256=<hex>")
```

and the archive file name it probes under `.../Downloads/<file>` is
hard-coded next to them. All three move with a release, and nothing in the
release tarball lists them, so `nix-update` can bump `version` and the source
hash but leaves the pre-fetched archives stale — the package would then build
against the previous release's dependency set. `generate-cache.py` parses those
files and writes the SRI form of each hash.

Two details that bite:

- The archives are copied into the source root under the exact name CMake
  looks for, so `kaldi_native_io` keeps its underscore.
- `cmake/onnxruntime*.cmake` are skipped, because nixpkgs supplies
  `onnxruntime` through `onnxruntime_SOURCE_DIR`; `portaudio` is skipped
  because the build disables it.

## Notes

- **`update.sh` assumes cwd is the nixpkgs root.** `nix-update -u` runs update
  scripts from `maintainers/scripts/update.nix`, which copies the script into
  the store and executes it from the root of the tree being updated — deriving
  paths from `$BASH_SOURCE` resolves to `/nix/store`, not to this directory.
  The shebang therefore carries `-I nixpkgs=.`.
- **`asio` and `websocketpp` are no longer behind `lib.optionals
  websocketSupport`.** The generated list is flat. With the default
  `websocketSupport = true` the set is identical to the hand-written one; with
  `false` the two archives are still fetched, but nothing uses them. Keeping
  the conditional would mean hand-maintaining which dependencies belong to the
  websocket feature.
- **No Darwin-specific code.** The expression is the same on every
  `lib.platforms.unix`; `alsa-lib` is the only Linux-only input. Upstream
  review is run on `x86_64-linux`, `aarch64-linux` and `aarch64-darwin`.
