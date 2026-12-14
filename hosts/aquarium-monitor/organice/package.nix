# Organice (https://github.com/200ok-ch/organice) built as static files.
# Not in nixpkgs; upstream's flake only has a devShell.
{ lib
, stdenv
, fetchFromGitHub
, fetchYarnDeps
, yarnConfigHook
, nodejs_24
, jq
, autoPatchelfHook
, webdavUrl ? ""
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "organice";
  version = "1.23-unstable-2026-12-13";

  src = fetchFromGitHub {
    owner = "200ok-ch";
    repo = "organice";
    rev = "fbcb0940989375edcbf395cd41d6e1fe34d9a0d3";
    hash = "sha256-ErdeTT5EIyW37+5DYHKDa2NoM8fELWzFLgT46RBGSZQ=";
  };

  yarnOfflineCache = fetchYarnDeps {
    yarnLock = "${finalAttrs.src}/yarn.lock";
    hash = "sha256-1Hu+1Nr7G4DLSzjfb5KmAciuE1A7/2qGs1FJmJj5/2M=";
  };

  # file: links to non-Org files (PDFs, images) open from /dav instead of as folders.
  patches = [ ./open-attachments.patch ];

  nativeBuildInputs = [ yarnConfigHook nodejs_24 jq autoPatchelfHook ];
  # Parcel's prebuilt native modules (swc, lightningcss, watcher) link libstdc++/libgcc_s.
  buildInputs = [ stdenv.cc.cc.lib ];
  # Prebuilt binaries for musl/other arches are in node_modules too; only patch what we can.
  autoPatchelfIgnoreMissingDeps = true;

  postPatch = ''
    # Upstream pins node ^24.23.0; nixpkgs may lag a patch release behind.
    jq '.engines.node = ""' package.json > package.json.new
    mv package.json.new package.json
    patchShebangs bin

    # Parcel inlines REACT_APP_* at build time.
    cat > .env <<EOF
    REACT_APP_DROPBOX_CLIENT_ID=
    REACT_APP_GITLAB_CLIENT_ID=
    REACT_APP_GITLAB_SECRET=
    REACT_APP_WEBDAV_URL=${webdavUrl}
    EOF
  '';

  # yarnConfigHook installs with --ignore-scripts; patch native modules before building.
  preBuild = ''
    autoPatchelf node_modules
  '';

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    yarn --offline build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    cp -r dist $out
    runHook postInstall
  '';

  dontFixup = true;

  meta = {
    description = "Org mode for the web, with WebDAV sync";
    homepage = "https://organice.200ok.ch";
    license = lib.licenses.agpl3Only;
  };
})
