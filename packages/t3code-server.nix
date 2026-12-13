{
  lib,
  stdenvNoCC,
  asar,
  makeWrapper,
  nodejs_24,
  t3code,
}:

# The desktop AppImage bundles the same headless server that `npx t3` ships,
# so reuse it rather than tracking a second upstream artifact.
stdenvNoCC.mkDerivation {
  pname = "t3code-server";
  inherit (t3code) version;

  dontUnpack = true;

  nativeBuildInputs = [
    asar
    makeWrapper
  ];

  installPhase = ''
    runHook preInstall

    resources=${t3code.appimageContents}/resources
    app="$out/lib/t3code"

    asar extract "$resources/app.asar" "$app"
    cp -rT "$resources/app.asar.unpacked" "$app"
    chmod -R u+w "$app"
    rm -rf "$app/apps/desktop"

    # These two headless endpoints are reachable through the encrypted
    # NetBird mesh. Keep upstream's HTTP restrictions for all other origins.
    ${lib.getExe nodejs_24} - "$app"/apps/server/dist/relayTracing-*.mjs <<'JS'
    const fs = require("node:fs");
    const allowed = JSON.stringify(["http://kiwi.netbird.cloud:33773", "http://vd.netbird.cloud:33773"]);
    const legacy = "&& !isTailnetHost(parsed.hostname)) return fail(new PeerLinkError({";
    const minified = /([\w$]+)\.protocol===`http:`&&!([\w$]+)\(\1\.hostname\)&&!([\w$]+)\(\1\.hostname\)(?=\?[^;]{0,300}would send the link's credentials unencrypted)/g;
    const changes = [];
    for (const file of process.argv.slice(2)) {
      const contents = fs.readFileSync(file, "utf8");
      const updated = contents
        .replaceAll(legacy, "&& !isTailnetHost(parsed.hostname) && !" + allowed + ".includes(parsed.origin)) return fail(new PeerLinkError({")
        .replace(minified, (guard, url) => guard + "&&!" + allowed + ".includes(" + url + ".origin)");
      if (updated !== contents) changes.push([file, updated]);
    }
    if (changes.length !== 1) throw new Error("Expected one T3 Code peer link HTTP guard");
    fs.writeFileSync(...changes[0]);
    JS

    makeWrapper ${lib.getExe nodejs_24} "$out/bin/t3" \
      --add-flags "$app/apps/server/dist/bin.mjs"

    runHook postInstall
  '';

  meta = t3code.meta // {
    description = "Headless T3 Code server for connecting from the browser or other devices";
    mainProgram = "t3";
  };
}
