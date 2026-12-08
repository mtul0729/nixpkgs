# Dashboard bundle for zeroclaw. The version tracks the workspace version in
# the zeroclaw source; web/package.json keeps its own 0.1.0 because the
# dashboard is not published separately.
{
  lib,
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  buildNpmPackage,
  importNpmLock,
  nodejs_24,
  runCommand,
  pkg-config,
  protobuf,
  aws-lc,
  sqlite,
}:

let
  version = "0.9.0";

  src = fetchFromGitHub {
    owner = "zeroclaw-labs";
    repo = "zeroclaw";
    tag = "v${version}";
    hash = "sha256-h5x5+ubEHLS6//Fge30wp2b+MBXSasXC/YNS3uk05bM=";
  };

  # `cargo xtask web spec-dump` renders the OpenAPI document and the two
  # TypeScript helper modules from the gateway's build_spec(), so the spec
  # cannot drift from the Rust types and no network is needed.
  xtaskWeb = rustPlatform.buildRustPackage {
    pname = "zeroclaw-xtask-web";
    inherit version src;

    cargoLock = {
      lockFile = ../zeroclaw/Cargo.lock;
      outputHashes = { };
    };

    cargoBuildFlags = [
      "-p"
      "xtask"
      "--bin"
      "web"
    ];

    nativeBuildInputs = [
      pkg-config
      protobuf
    ];

    # `xtask web` links the gateway crate, which pulls in the same native
    # libraries as the main zeroclaw binary.
    buildInputs = [
      stdenv.cc.cc
      aws-lc
      sqlite
    ];

    doCheck = false;
  };

  openapiSpec = runCommand "zeroclaw-openapi-spec" { } ''
    mkdir -p $out
    ${xtaskWeb}/bin/web spec-dump --out $out
  '';
in
buildNpmPackage {
  pname = "zeroclaw-web";
  inherit version;

  src = "${src}/web";

  nodejs = nodejs_24;
  npmDeps = importNpmLock { npmRoot = ./npm; };
  npmConfigHook = importNpmLock.npmConfigHook;

  preBuild = ''
    cp ${openapiSpec}/api-descriptions.ts src/lib/api-descriptions.ts
    cp ${openapiSpec}/api-enums.ts src/lib/api-enums.ts
    npx --no-install openapi-typescript ${openapiSpec}/openapi.json \
      -o src/lib/api-generated.ts
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/zeroclaw-web
    cp -r dist/. $out/share/zeroclaw-web/
    runHook postInstall
  '';

  meta = {
    description = "Web dashboard for ZeroClaw";
    homepage = "https://github.com/zeroclaw-labs/zeroclaw";
    license = lib.licenses.mit;
  };
}
