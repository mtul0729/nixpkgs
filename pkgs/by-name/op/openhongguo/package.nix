{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "openhongguo";
  version = "0.4.2";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "beilunyang";
    repo = "openhongguo";
    tag = "v${finalAttrs.version}";
    hash = "sha256-+k4R72JSAC7Z7qXASj/LFc3BBm4NTSH8Hb/DXP/9RWk=";
  };

  vendorHash = null;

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
