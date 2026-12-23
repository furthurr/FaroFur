#!/usr/bin/env python3
"""Gate del ZIP, GitHub Releases y el feed firmado de FaroFur."""

import argparse
import base64
import filecmp
import hashlib
import json
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path


REPO = "https://github.com/furthurr/FaroFur"
API = "https://api.github.com/repos/furthurr/FaroFur"
PUBLIC_FEED = "https://raw.githubusercontent.com/furthurr/FaroFur/main/updates/appcast.xml"
BUNDLE_ID = "org.farofur.prototype"
NS = {"s": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
ED_SIGNATURE = "{" + NS["s"] + "}edSignature"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args, capture=False):
    result = subprocess.run(args, stdin=subprocess.DEVNULL, text=True,
                            stdout=subprocess.PIPE if capture else None)
    require(result.returncode == 0, f"Falló {Path(args[0]).name} (código {result.returncode}).")
    return result.stdout


def fetch(url, output, fresh=False):
    options = ("-H", "Cache-Control: no-cache", "-H", "Pragma: no-cache") if fresh else ()
    run("/usr/bin/curl", "--disable", "--fail", "--silent", "--show-error", "--location",
        "--proto", "=https", "--proto-redir", "=https", "--max-time", "90",
        *options, "--output", str(output), url)


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(65536), b""):
            sha.update(block)
    return sha.hexdigest()


def plist(path):
    with path.open("rb") as source:
        return plistlib.load(source)


def check_bundle(args, archive, work):
    reference = plist(args.reference_plist)
    public_key = reference.get("SUPublicEDKey", "")
    require(len(base64.b64decode(public_key, validate=True)) == 32,
            "La referencia no contiene una clave pública Ed25519 válida.")
    require(reference.get("CFBundleIdentifier") == BUNDLE_ID and
            reference.get("SUFeedURL") == PUBLIC_FEED, "ID o canal de referencia inesperado.")
    extracted = work / "extracted"
    extracted.mkdir()
    run("/usr/bin/ditto", "-x", "-k", str(archive), str(extracted))
    info = plist(extracted / "FaroFur.app/Contents/Info.plist")
    for key, expected in (
        ("CFBundleShortVersionString", args.version), ("CFBundleVersion", args.build),
        ("CFBundleIdentifier", BUNDLE_ID), ("SUPublicEDKey", public_key),
        ("SUFeedURL", PUBLIC_FEED), ("SURequireSignedFeed", True),
        ("SUVerifyUpdateBeforeExtraction", True), ("SURequireFeedBundleIdentifier", True),
    ):
        require(info.get(key) == expected, f"{key} del ZIP no coincide con el valor esperado.")
    return public_key


def one(parent, path):
    elements = parent.findall(path, NS)
    require(len(elements) == 1, f"El appcast debe contener exactamente un {path}.")
    return elements[0]


def enclosure(feed, args, url, size):
    root = ET.parse(feed).getroot()
    require(root.tag == "rss", "El appcast no es RSS.")
    channel = one(root, "channel")
    require(one(channel, "s:bundleIdentifier").text == BUNDLE_ID, "ID del appcast incorrecto.")
    items = {}
    for item in channel.findall("item"):
        build = one(item, "s:version").text or ""
        require(re.fullmatch(r"[1-9][0-9]*", build), "Build de Sparkle no numérica.")
        require(build not in items, f"Build {build} duplicada en el appcast.")
        items[build] = item
    require(items and max(items, key=int) == args.build,
            f"Appcast antiguo o incorrecto: la build más reciente debe ser {args.build}.")
    item = items[args.build]
    require(one(item, "s:shortVersionString").text == args.version, "Versión del appcast incorrecta.")
    asset = one(item, "enclosure")
    require(asset.get("url") == url, "URL del enclosure distinta de la URL exacta del asset.")
    require(asset.get("length") == str(size), "Tamaño del enclosure distinto del ZIP.")
    if args.mode != "promoted":
        require(not item.findall("s:deltas", NS), "El catálogo de prueba no debe contener deltas.")
    signature = asset.get(ED_SIGNATURE, "")
    require(len(base64.b64decode(signature, validate=True)) == 64,
            "El enclosure no contiene una firma Sparkle válida.")
    return signature


def verify_signatures(args, archive, feed, signature, public_key):
    sparkle = args.sparkle_bin.resolve()
    account_key = run(str(sparkle / "generate_keys"), "--account", "FaroFur", "-p", capture=True)
    require(account_key.strip() == public_key, "La cuenta Sparkle no coincide con la clave pública de referencia.")
    tool = str(sparkle / "sign_update")
    run(tool, "--account", "FaroFur", "--verify", str(feed))
    run(tool, "--account", "FaroFur", "--verify", str(archive), signature)
    print("Sparkle: firmas del feed y del ZIP válidas.", flush=True)


def check_published(args, archive, checksum, url, sha, work):
    tag_ref = f"refs/tags/{args.tag}"
    refs = dict(line.split("\t")[::-1] for line in run(
        "git", "ls-remote", "--exit-code", REPO + ".git", tag_ref, tag_ref + "^{}", capture=True
    ).splitlines())
    require(refs.get(tag_ref + "^{}") == args.commit,
            "El tag anotado oficial no apunta al commit esperado.")
    release_file = work / "release.json"
    fetch(f"{API}/releases/tags/{args.tag}", release_file)
    release = json.loads(release_file.read_bytes())
    require(release.get("tag_name") == args.tag and release.get("draft") is False and
            release.get("prerelease") is (args.mode == "published"),
            "La release no coincide con el tag o con el estado de publicación esperado.")
    for local, expected_url, expected_sha in ((archive, url, sha),
                                               (checksum, url + ".sha256", digest(checksum))):
        matches = [asset for asset in release["assets"] if asset["name"] == local.name]
        require(len(matches) == 1, f"Falta un asset único: {local.name}.")
        asset = matches[0]
        require(asset["browser_download_url"] == expected_url and
                asset["size"] == local.stat().st_size and asset["digest"] == f"sha256:{expected_sha}",
                f"URL, tamaño o SHA-256 publicado distinto de {local.name}.")
        downloaded = work / ("public-" + local.name)
        fetch(expected_url, downloaded)
        require(filecmp.cmp(local, downloaded, shallow=False), f"Los bytes publicados difieren: {local.name}.")
    print(f"GitHub: tag {args.tag} en {args.commit}; ZIP y checksum idénticos.", flush=True)


def verify(args, work):
    require(re.fullmatch(r"(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}", args.version),
            "Versión no válida.")
    require(re.fullmatch(r"[1-9][0-9]*", args.build), "Build no válida.")
    require(re.fullmatch(re.escape("v" + args.version) + r"(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?",
                         args.tag), "El tag debe corresponder a la versión.")
    require(args.mode == "local" or re.fullmatch(r"[0-9a-f]{40}", args.commit or ""),
            "Se requiere el SHA completo del commit para verificar GitHub.")
    expected_name = f"FaroFur-{args.tag[1:]}-macOS.zip"
    require(args.zip.name == expected_name and args.checksum.name == expected_name + ".sha256",
            "El nombre del ZIP o checksum no corresponde al tag.")
    archive = work / expected_name
    checksum = work / (expected_name + ".sha256")
    feed = work / "appcast.xml"
    shutil.copyfile(args.zip, archive)
    shutil.copyfile(args.checksum, checksum)
    shutil.copyfile(args.appcast, feed)
    sha = digest(archive)
    checksum_line = re.fullmatch(r"([0-9a-f]{64}) [ *]([^/\n]+)\n?", checksum.read_text("ascii"))
    require(checksum_line and checksum_line.groups() == (sha, expected_name),
            "SHA-256 o nombre declarado en el checksum distinto del ZIP.")
    size = archive.stat().st_size
    url = f"{REPO}/releases/download/{args.tag}/{expected_name}"
    public_key = check_bundle(args, archive, work)
    signature = enclosure(feed, args, url, size)
    verify_signatures(args, archive, feed, signature, public_key)
    if args.mode != "local":
        check_published(args, archive, checksum, url, sha, work)
    if args.mode == "promoted":
        public_feed = work / "public-appcast.xml"
        fetch(f"{PUBLIC_FEED}?farofur_verify={uuid.uuid4().hex}", public_feed, fresh=True)
        signature = enclosure(public_feed, args, url, size)
        verify_signatures(args, archive, public_feed, signature, public_key)
        print(f"Feed público vigente para build {args.build}: {PUBLIC_FEED}", flush=True)
    print(f"Verificado ({args.mode}): {args.version} build {args.build}, {BUNDLE_ID}\n"
          f"{url}\nTamaño: {size} bytes; SHA-256: {sha}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("local", "published", "promoted"))
    for name in ("zip", "checksum", "appcast", "reference-plist", "sparkle-bin"):
        parser.add_argument("--" + name, required=True, type=Path)
    for name in ("tag", "version", "build"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--commit")
    args = parser.parse_args()
    try:
        with tempfile.TemporaryDirectory(prefix="farofur-release-verify.") as temp:
            verify(args, Path(temp))
    except (ValueError, OSError, ET.ParseError, plistlib.InvalidFileException, KeyError) as error:
        parser.exit(1, f"No verificado: {error}\n")


if __name__ == "__main__":
    main()
