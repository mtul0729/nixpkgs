{
  lib,
  buildGoModule,
  fetchFromGitHub,
  fetchpatch,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "openhongguo";
  version = "0.4.1";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "beilunyang";
    repo = "openhongguo";
    tag = "v${finalAttrs.version}";
    hash = "sha256-4vSl12abf0F5/YPHHCWX+wd6AKZ6JacUb3EnuMCOdGI=";
  };

  vendorHash = null;

  # Upstream PR: https://github.com/beilunyang/openhongguo/pull/30
  # Base: v0.4.1 (cac5dbc0e1150c0f93e309d8de68bb483f50f499).
  # Remove once a release contains commit 730b6c37b0e15712dd20968438e85aa768f703d0.
  patches = [
    (fetchpatch {
      name = "fix-anonymous-empty-response.patch";
      url = "https://github.com/beilunyang/openhongguo/commit/730b6c37b0e15712dd20968438e85aa768f703d0.patch";
      hash = "sha256-aI0ltV17g93oHS3LxS5KwE/wxwD5U2Fs9vlQfLw1hUE=";
    })
  ];

  subPackages = [ "cmd/ohg" ];

  ldflags = [
    "-s"
    "-w"
  ];

  doCheck = false;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Unofficial CLI for browsing and playing Hongguo short dramas";
    homepage = "https://github.com/beilunyang/openhongguo";
    changelog = "https://github.com/beilunyang/openhongguo/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ myul ];
    mainProgram = "ohg";
    platforms = lib.platforms.unix;
  };
})
