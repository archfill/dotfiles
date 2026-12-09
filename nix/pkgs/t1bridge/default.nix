{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  curl,
  libarchive,
  openssl,
  systemd,
  xz,
}:

let
  source = import ./source.nix { inherit fetchFromGitHub; };
in
rustPlatform.buildRustPackage {
  pname = "t1bridge";
  inherit (source) version src;

  cargoLock = {
    lockFile = "${source.src}/Cargo.lock";
  };

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    curl
    libarchive
    openssl
    systemd
    xz
  ];

  # ユニットテストの一部が実環境前提のため、ビルド時はスキップ
  doCheck = false;

  buildPhase = ''
    runHook preBuild
    cargo build --offline --frozen --release \
      -p t1-touchbar-hw --bin t1-touchbar-hw --features service
    cargo build --offline --frozen --release \
      -p t1-touchbar --bin t1-touchbar
    cargo build --offline --frozen --release \
      -p t1-import --bin t1bridge
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 target/release/t1-touchbar-hw "$out/bin/t1-touchbar-hw"
    install -Dm755 target/release/t1-touchbar "$out/bin/t1-touchbar"
    install -Dm755 target/release/t1bridge "$out/bin/t1bridge"
    runHook postInstall
  '';

  meta = {
    description = "Apple T1 iBridge userspace services (Touch Bar)";
    homepage = "https://github.com/standardagents/t1bridge";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
}
