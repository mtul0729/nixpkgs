{
  lib,
  fetchFromGitHub,
  rustPackages_1_100,
  gitMinimal,
  versionCheckHook,
  nix-update-script,
}:
rustPackages_1_100.rustPlatform.buildRustPackage (finalAttrs: {
  pname = "iwe";
  version = "0.41.1";

  src = fetchFromGitHub {
    owner = "iwe-org";
    repo = "iwe";
    tag = "iwe-v${finalAttrs.version}";
    hash = "sha256-Sq+JUroUZc1lPla1RO93F3yvuUPn0lYNXtiu+VRvHME=";
  };

  cargoHash = "sha256-WfftupABTDoUsYzRdpD7VJ7FGtkqRtDb+LYfiCyJgi0=";

  cargoBuildFlags = [
    "--package=iwe"
    "--package=iwec"
    "--package=iwes"
  ];

  nativeCheckInputs = [ gitMinimal ];
  __darwinAllowLocalNetworking = true;

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--version-regex"
      "^iwe-v(.*)$"
    ];
  };

  meta = {
    description = "Personal knowledge management system (editor plugin & command line utility)";
    homepage = "https://iwe.md/";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [
      phrmendes
      HeitorAugustoLN
    ];
    mainProgram = "iwe";
  };
})
