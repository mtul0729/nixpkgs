# SiYuan server

This fork carries only `siyuan-server`: the upstream kernel, web UI and OCR
assets packaged for the NixOS module. The desktop `siyuan` package and its
preview channel are deliberately not carried in this fork. The upstream
packaging PR, [#576868](https://github.com/NixOS/nixpkgs/pull/576868), is left
untouched while desktop-client maintenance is paused.

## Packaging notes

- **Server output.** `package.nix` builds the kernel plus the web UI directly,
  without Electron. It copies `app/pandoc/pandoc-resources` rather than
  symlinking it, so the 343 MiB source tree does not become a runtime
  dependency.

- **Offline OCR resources.** Upstream's `beforePack` hook downloads OCR models,
  which a Nix build cannot do. `ocrSetup` stages those models from
  `ocr-assets.json` and replaces the hook with a no-op. The manifest is a
  verbatim copy of upstream's `scripts/ocr-assets.json`, so model changes have
  to be refreshed with the release pin.

- **Independent server pin.** `pins.json` and `update.sh` belong only to
  `siyuan-server`. The script follows plain upstream releases, rotates every
  fixed-output pin and refreshes the OCR manifest. Only this derivation exposes
  `passthru.updateScript`, so the desktop packages cannot move with it.

## Fork-only patches

`unlock-local-features-kernel.patch` and `hide-account-entry.patch` adapt the
SiYuan patches from
[`appdev/siyuan-unlock@4b8421e`](https://github.com/appdev/siyuan-unlock/tree/4b8421e7148575d34bea80f32027be0a1a788c18/patches/siyuan)
to the exact `v3.9.1` source tree. The kernel creates and persists a local
identity at startup, replacing any existing account, keeps the paid/subscriber
gates enabled when cloud authentication fails, and stops the periodic cloud
account refresh. The server UI patch hides the account group and the top-bar
entry that opens it. Recheck both patches whenever `pins.json` advances.

This enables features gated locally by SiYuan's paid/subscriber checks,
including third-party S3/WebDAV sync. It does not provide official SiYuan
cloud sync: that service depends on a real cloud account and server-side
authorization, while this identity intentionally replaces the account state.

`local-host-without-port.patch` makes `util.IsLocalHost` accept local hosts
without a port, matching `IsLocalHostname` and the WebSocket request helper.
HTTPS on port 443 omits the port, so `https://siyuan.localhost` previously
failed SiYuan's local-access check and asked for a lock-screen password.
The patch is based on `v3.9.1`; drop it once upstream accepts portless local
hosts in `kernel/util/net.go`.
