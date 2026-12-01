# SPDX-FileCopyrightText: 2026 HeyValue
# SPDX-License-Identifier: GPL-2.0-or-later
"""Write THIRD-PARTY-NOTICES.txt for the HeyCloud AppImage (Linux counterpart of scripts/third-party/make-notices.ps1).

Runs inside the upstream build container (called by scripts/linux/appdir-hook.sh). Every ELF file in the AppDir must be
covered, or the build fails:
  * by a component in scripts/linux/components.json ('files' = regexes on the path relative to the AppDir), whose
    'version' is checked against the Craft install.db of the image when 'craftPackage' is set; or
  * automatically, when the library was copied from the image's system dirs (/usr/lib64, /lib64): the owning RPM is
    looked up and grouped by source RPM (name, version, license). License texts = the %license files of any installed
    package built from that source RPM; if it has none (several EL9 packages declare none), the texts listed under
    "systemTexts" -> "<source rpm name>-<version>" in components.json (licenses/rpm/), so a changed RPM version fails.
"""
import argparse
import json
import os
import re
import sqlite3
import subprocess
import sys
from collections import OrderedDict

CRAFT_ROOT = "/root/linux-gcc-x86_64"
INSTALL_DB = CRAFT_ROOT + "/etc/blueprints/install.db"
SYSTEM_LIB_DIRS = ["/usr/lib64", "/lib64", "/usr/lib"]
RULE = "=" * 100


def is_elf(path):
    try:
        with open(path, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def craft_versions():
    db = sqlite3.connect("file:%s?mode=ro" % INSTALL_DB, uri=True)
    out = {}
    for pkg, ver in db.execute("SELECT packagePath, version FROM packageList"):
        out[pkg] = re.sub(r"-\d+$", "", re.sub(r"^[A-Za-z0-9_]+-(?=\d)", "", ver))  # libp11-0.4.21 / 6.11.2-2
    return out


def index_by_basename(roots):
    idx = {}
    for root in roots:
        for d, _, files in os.walk(root):
            for f in files:
                idx.setdefault(f, []).append(os.path.join(d, f))
    return idx


RPM_QF = "%{NAME}\t%{VERSION}\t%{RELEASE}\t%{LICENSE}\t%{URL}\t%{SOURCERPM}\n"


def srpm_name(srpm):  # libglvnd-1.3.4-1.el9.src.rpm -> libglvnd
    return re.sub(r"-[^-]+-[^-]+\.src\.rpm$", "", srpm)


def rpm_info(path):
    r = subprocess.run(["rpm", "-qf", "--qf", RPM_QF, path], capture_output=True, text=True)
    if r.returncode != 0:
        return None
    name, ver, rel, lic, url, srpm = r.stdout.splitlines()[0].split("\t")
    return {"name": name, "version": ver, "release": rel, "license": lic, "homepage": url,
            "srpm": srpm, "source": srpm_name(srpm), "packages": []}


def rpm_license_files(srpm):
    """%license (else COPYING-like %doc) files of every installed package built from this source RPM."""
    r = subprocess.run(["rpm", "-qa", "--qf", "%{NAME}\t%{SOURCERPM}\n"], capture_output=True, text=True)
    pkgs = sorted(l.split("\t")[0] for l in r.stdout.splitlines() if l.endswith("\t" + srpm))
    files = []
    for name in pkgs:
        r = subprocess.run(["rpm", "-q", "--licensefiles", name], capture_output=True, text=True)
        files += [l for l in r.stdout.splitlines() if l.startswith("/") and os.path.isfile(l)]
        r = subprocess.run(["rpm", "-q", "--docfiles", name], capture_output=True, text=True)
        files += [l for l in r.stdout.splitlines()
                  if os.path.isfile(l) and re.search(r"(COPYING|LICEN[SC]E)", os.path.basename(l), re.I)]
    seen, out = set(), []
    for f in files:  # identical texts from sibling packages only once
        key = read_text(f)
        if key not in seen:
            seen.add(key)
            out.append(f)
    return out


def read_text(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read().rstrip() + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--appdir", required=True)
    ap.add_argument("--repo", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--commit", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--repo-url", default="https://github.com/mdobra/heyvalue-desktop")
    a = ap.parse_args()

    here = os.path.dirname(os.path.abspath(__file__))
    cfg = json.load(open(os.path.join(here, "components.json"), encoding="utf-8"))
    comps = cfg["components"]
    for c in comps:
        c["_re"] = [re.compile(x) for x in c["files"]]
        c["_files"] = []

    problems = []
    versions = craft_versions()
    for c in comps:
        if c.get("craftPackage"):
            cv = versions.get(c["craftPackage"])
            if cv is None:
                problems.append("%s: Craft package %s not in install.db" % (c["name"], c["craftPackage"]))
            elif cv != c["version"]:
                problems.append("%s: components.json says %s, install.db has %s (%s) - update the entry and its "
                                "license text" % (c["name"], c["version"], cv, c["craftPackage"]))

    elfs = []
    for d, _, files in os.walk(a.appdir):
        for f in files:
            p = os.path.join(d, f)
            if not os.path.islink(p) and is_elf(p):
                elfs.append(os.path.relpath(p, a.appdir))
    elfs.sort()

    sys_idx = index_by_basename([x for x in SYSTEM_LIB_DIRS if os.path.isdir(x)])
    # linuxdeploy resolves libraries with the Craft root first in LD_LIBRARY_PATH (admin/linux/build-appimage.sh), so a
    # name that exists there came from Craft and must be in components.json, even if EL9 has an RPM with the same name.
    craft_idx = index_by_basename([os.path.join(CRAFT_ROOT, d) for d in ("lib", "lib64", "bin", "plugins", "qml")])
    system = OrderedDict()  # rpm name -> info
    for rel in elfs:
        hits = [c for c in comps if any(r.search(rel) for r in c["_re"])]
        if len(hits) == 1:
            hits[0]["_files"].append(rel)
            continue
        if len(hits) > 1:
            problems.append("%s matches several components: %s" % (rel, ", ".join(c["name"] for c in hits)))
            continue
        base = os.path.basename(rel)
        if base in craft_idx:
            problems.append("%s: from the Craft root (%s) but not covered by scripts/linux/components.json"
                            % (rel, craft_idx[base][0]))
            continue
        info = None
        for cand in sys_idx.get(base, []):
            if not os.path.realpath(cand).startswith(CRAFT_ROOT):
                info = rpm_info(cand)
                if info:
                    break
        if not info:
            problems.append("%s: not covered by scripts/linux/components.json and not from a system RPM" % rel)
            continue
        entry = system.setdefault(info["source"], dict(info, files=[]))
        entry["files"].append(rel)
        if info["name"] not in entry["packages"]:
            entry["packages"].append(info["name"])

    texts = {}

    def text_of(t):
        if t.startswith("/"):
            path = os.path.join(a.repo, t.lstrip("/"))
        elif t.startswith("craft:"):
            path = os.path.join(CRAFT_ROOT, t[len("craft:"):])
        else:
            path = os.path.join(here, "licenses", t)
            if not os.path.isfile(path):  # shared with the Windows notices (same version and text)
                path = os.path.join(a.repo, "scripts/third-party/licenses", t)
        if not os.path.isfile(path):
            problems.append("license text missing: %s" % t)
            return ""
        return texts.setdefault(t, read_text(path))

    for c in comps:
        if c["_files"] or c.get("always"):
            for t in c["texts"]:
                text_of(t)
    sys_texts = cfg.get("systemTexts", {})
    for info in system.values():
        info["texts"] = rpm_license_files(info["srpm"])
        key = "%s-%s" % (info["source"], info["version"])
        if not info["texts"]:
            if key in sys_texts:
                info["texts"] = [os.path.join(here, "licenses", t) for t in sys_texts[key]]
                missing = [t for t in info["texts"] if not os.path.isfile(t)]
                problems += ["license text missing: %s" % t for t in missing]
            else:
                problems.append("RPM %s (source %s, %s): no license file in the image - add the upstream texts of "
                                "version %s under \"systemTexts\" -> \"%s\" in components.json"
                                % (", ".join(info["packages"]), info["srpm"], ", ".join(info["files"]),
                                   info["version"], key))

    unused = [c["name"] for c in comps if not c["_files"] and not c.get("always")]
    if problems:
        print("make-notices: FAILED", file=sys.stderr)
        for p in problems:
            print("  - " + p, file=sys.stderr)
        sys.exit(1)

    tag = "heycloud-" + a.version
    out = []
    out.append("HeyCloud %s for Linux (AppImage) - third-party notices" % a.version)
    out.append("")
    out.append("HeyCloud is free software, licensed under the GNU General Public License version 2 or later.")
    out.append("Corresponding source: %s (tag %s, commit %s)." % (a.repo_url, tag, a.commit))
    out.append("Third-party components shipped in this AppImage are listed below with their licenses.")
    out.append("Build environment: %s" % os.environ.get("HEYCLOUD_IMAGE", "upstream Nextcloud AppImage CI image (AlmaLinux 9)"))
    out.append("")
    listed = [c for c in comps if c["_files"] or c.get("always")]
    printed = {}  # normalised text -> section where it was printed in full

    def emit(section, label, body):
        key = re.sub(r"\s+", " ", body).strip()
        out.append("-" * 40 + " " + label)
        if key in printed:
            out.append("(Same text as printed in full under \"%s\" above.)\n" % printed[key])
        else:
            printed[key] = section
            out.append(body)
    out.append(RULE)
    out.append("Contents")
    for i, c in enumerate(listed, 1):
        out.append("  %2d. %s %s (%s)" % (i, c["name"], c["version"].replace("@APPVERSION@", a.version), c["license"]))
    for i, info in enumerate(system.values(), len(listed) + 1):
        out.append("  %2d. %s %s (%s) [AlmaLinux 9 package]" % (i, info["source"], info["version"], info["license"]))
    out.append("")
    for c in listed:
        out.append(RULE)
        out.append("%s %s" % (c["name"], c["version"].replace("@APPVERSION@", a.version)))
        out.append("License:   %s" % c["license"])
        out.append("Copyright: %s" % c["copyright"])
        out.append("Homepage:  %s" % c["homepage"])
        if c.get("note"):
            out.append("Note:      %s" % c["note"])
        out.append("Files:     %s" % ", ".join(c["_files"]) if c["_files"] else "Files:     (bundled data)")
        out.append("")
        section = "%s %s" % (c["name"], c["version"].replace("@APPVERSION@", a.version))
        for t in c["texts"]:
            emit(section, os.path.basename(t), text_of(t))
    for info in system.values():
        out.append(RULE)
        out.append("%s %s (AlmaLinux 9 package)" % (info["source"], info["version"]))
        out.append("License:   %s" % info["license"])
        out.append("Homepage:  %s" % info["homepage"])
        out.append("Packages:  %s, release %s" % (", ".join(info["packages"]), info["release"]))
        out.append("Source:    source RPM %s (AlmaLinux 9: https://vault.almalinux.org/ or https://git.almalinux.org/rpms/%s)"
                   % (info["srpm"], info["source"]))
        out.append("Files:     %s" % ", ".join(info["files"]))
        out.append("")
        for t in info["texts"]:
            emit("%s %s" % (info["source"], info["version"]), os.path.basename(t), read_text(t))
    with open(a.out, "w", encoding="utf-8") as f:
        f.write("\n".join(out).rstrip() + "\n")
    print("make-notices: %d ELF files, %d components, %d system packages -> %s"
          % (len(elfs), len(listed), len(system), a.out))
    if unused:
        print("make-notices: note, components with no shipped file: " + ", ".join(unused))


if __name__ == "__main__":
    main()
