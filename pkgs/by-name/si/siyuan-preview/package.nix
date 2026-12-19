# Upstream's pre-release channel: the highest of stable/rc/beta/alpha, so it is
# sometimes the same version as `siyuan` right after a stable release. Kept in
# this fork only — the upstream PR carries the stable channel alone.
#
# Linux only: the pre-release is used on Linux, and nobody has verified the
# darwin leg of this channel.
{ siyuan }:
let
  preview = siyuan.override {
    channel = "preview";
  };
in
# Updates are paused: the preview channel is pinned until it is worth
# maintaining again. Dropping this override resumes automatic updates.
preview.overrideAttrs (old: {
  passthru = builtins.removeAttrs old.passthru [ "updateScript" ];
})
