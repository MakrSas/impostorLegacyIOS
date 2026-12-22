#!/usr/bin/env python3
"""Package explicitly tracked upstream data; audit every physical Mach-O and relative install name."""
import argparse, collections, hashlib, json, os, plistlib, re, shutil, struct, subprocess, sys
from pathlib import Path

SOURCES = {"assets/legacy": "assets", "assets/embeds": "assets", "content/securitydlc": "content/securitydlc"}
UNUSED_VLC = {"libmacosx_plugin.dylib": "standalone VLC.app UI/Sparkle",
              "libosx_notifications_plugin.dylib": "standalone Growl notifications"}
def git(*args):
    return subprocess.check_output(["git", *args])
def files():
    paths={}
    normalized={}
    import unicodedata
    for base,dst in SOURCES.items():
        for raw in git("ls-files", "-z", "--", base).split(b"\0"):
            if not raw: continue
            p=Path(os.fsdecode(raw))
            dest=Path(dst) / p.relative_to(base)
            canon=unicodedata.normalize("NFD",str(dest)).casefold()
            if canon in normalized: raise ValueError(f"case or Unicode path collision: {p} vs {normalized[canon]}")
            normalized[canon]=p
            paths[dest]=p
    return paths
def count(paths):
    stats={}
    for name,prefix in [("base","assets/songs"),("security","content/securitydlc/songs")]:
        roots=sorted({d.parent for d in paths if d.name=="Inst.ogg" and Path(prefix) in d.parents})
        no_charts=[str(d) for d in roots if not any(k.parent==d/"data" and k.suffix==".json" and k.name!="events.json" for k in paths)]
        if no_charts: raise ValueError(f"instrumentals without charts: {no_charts}")
        stats[name+"_songs"]=len(roots)
    if stats!={"base_songs":57,"security_songs":5}:
        raise ValueError(f"song inventory differs from pinned upstream: {stats}")
    return stats
def digest(p):
    h=hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""): h.update(chunk)
    return h.digest()
def cmd(*args):
    return subprocess.check_output(list(map(str,args)),text=True)
def require(cond,msg):
    if not cond: raise ValueError(msg)
def collect_deps(app,main,arch):
    magic={"feedface","cefaedfe","feedfacf","cffaedfe","cafebabe","bebafeca","cafebabf","bfbafeca"}
    paths=[]
    macos=main.parent
    for root in (macos,app/"Contents/Frameworks",app/"Contents/PlugIns"):
        if not root.exists(): continue
        for p in root.rglob("*"):
            if not p.is_file() or p.is_symlink(): continue
            with p.open("rb") as f: prefix=f.read(4).hex()
            if prefix in magic: paths.append(p)
    require(main in paths, "main is not Mach-O")
    # Xcode's lipo treats *all* arguments after -verify_arch as architecture names.
    # Inspect the input first. Report all mismatched plug-ins in one audit pass.
    wrong = []
    for p in paths:
        slices = cmd("lipo", p, "-archs").split()
        if arch not in slices: wrong.append(f"{p.relative_to(app)}: {' '.join(slices)}")
    require(not wrong, f"Missing {arch} slices (" + str(len(wrong)) + "): " + "; ".join(wrong[:30]))
    cmd("lipo", main, "-verify_arch", arch)
    def expand(name,owner):
        return name.replace("@executable_path",str(macos)).replace("@loader_path",str(owner.parent))
    def rpaths(p):
        return [Path(expand(i,p)).resolve() for i in re.findall(r"cmd LC_RPATH\s+cmdsize \d+\s+path (.+?) \(offset \d+\)",cmd("otool","-arch",arch,"-l",p))]
    mainr=rpaths(main)
    for p in paths:
        dirs=mainr+rpaths(p)
        for line in cmd("otool","-arch",arch,"-L",p).splitlines()[1:]:
            dep=line.strip().split(" (compatibility version")[0]
            if dep.startswith(("/System/Library/","/usr/lib/")): continue
            # The first output line in a dylib can be LC_ID_DYLIB (its own install name).
            if p.suffix in (".dylib",".ndll") and Path(dep).name==p.name: continue
            if dep.startswith("@rpath/"):
                candidates=[d/dep[7:] for d in dirs]
            elif dep.startswith(("@loader_path/","@executable_path/")):
                candidates=[Path(expand(dep,p))]
            else: candidates=[]
            require(any(c.exists() and c.resolve().is_relative_to(app) for c in candidates),f"{p.name}: non-bundled dependency {dep}; candidates={candidates}")
    return paths
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--inventory",action="store_true")
    parser.add_argument("--arch",choices=("arm64","x86_64"),default="arm64")
    parser.add_argument("--app",type=Path); parser.add_argument("--report",type=Path)
    args=parser.parse_args()
    paths=files()
    stats={"tracked_source_files":len(paths),**count(paths)}
    if args.inventory: print(json.dumps(stats)); return
    require(sys.platform=="darwin" and args.app and args.report, "requires macOS, --app and --report")
    app=args.app.resolve()
    res=app/"Contents/Resources"
    require(app.suffix==".app" and res.is_dir(),f"missing bundle: {app}")
    info=plistlib.loads((app/"Contents/Info.plist").read_bytes())
    main=app/"Contents/MacOS"/info["CFBundleExecutable"]
    sha=hashlib.sha256()
    # Engine deliberately uses native directory enumeration as well as OpenFL's asset manifest.
    # Embeds are kept embedded and are additionally materialized for that path.
    for dest,src in sorted(paths.items()):
        out=res/dest
        require(not src.is_symlink() and src.is_file(),f"missing tracked source: {src}")
        with src.open("rb") as f: prefix=f.read(50)
        require(not prefix.startswith(b"version https://git-lfs.github.com/spec/"),f"unfetched LFS object: {src}")
        expected=digest(src)
        if not out.is_file() or out.stat().st_size != src.stat().st_size or digest(out)!=expected:
            out.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(src,out)
        require(out.is_file() and digest(out)==expected,f"asset mismatch: {dest}")
        sha.update(str(dest).encode()+b"\0"+expected)
    require((res/"assets/videos/intro.mp4").stat().st_size>10000, "missing intro video")
    require((res/"content/securitydlc/meta.json").is_file(), "missing DLC package")
    # Only remove the standalone VLC GUI and legacy desktop-notification interfaces. hxvlc uses
    # libvlc directly, supplies its own video surface, and never opens a VLC.app Cocoa interface.
    for name in UNUSED_VLC:
        p=main.parent/"plugins"/name
        if p.is_file(): p.unlink()
    excluded_accelerators={}
    if args.arch=="arm64":
        # VLC 3.0's six MMX/SSE2 color converters contain Intel code only. Their generic
        # converters are bundled by hxvlc too. Never discard arbitrary incompatible code.
        for stem in ("i420_rgb","i420_yuy2","i422_yuy2"):
            generic=main.parent/"plugins"/f"lib{stem}_plugin.dylib"
            require(generic.is_file() and args.arch in cmd("lipo",generic,"-archs").split(),
                    f"No native {stem} color-conversion implementation: {generic}")
            for isa in ("mmx","sse2"):
                fast=main.parent/"plugins"/f"lib{stem}_{isa}_plugin.dylib"
                if not fast.exists(): continue
                slices=set(cmd("lipo",fast,"-archs").split())
                if args.arch in slices: continue
                require(slices=={"x86_64"},f"Unexpected slices for {fast.name}: {slices}")
                excluded_accelerators[fast.name]=generic.name
                fast.unlink()
    require((main.parent/"lib/libvlc.dylib").is_file(),"libvlc is missing")
    require(any((main.parent/"plugins").glob("*avcodec*")), "VLC decoder is missing")
    # Nested-code locations must contain signed native code, not Java resources.
    # Preserve both original jars byte-for-byte, and advertise their new data location
    # to libbluray in MacFiles.prepare() rather than dropping the library's resources.
    bdj=res/"VLC/bdj"
    bdj.mkdir(parents=True,exist_ok=True)
    for name in ("libbluray-j2se-1.3.2.jar","libbluray-awt-j2se-1.3.2.jar"):
        src=main.parent/"plugins"/name
        dst=bdj/name
        if src.is_file(): shutil.move(src,dst)
        require(dst.is_file() and dst.stat().st_size>100, f"Missing BD-J resource: {name}")
    notices=res/"ThirdPartyNotices"
    notices.mkdir(exist_ok=True)
    shutil.copyfile("LICENSE",notices/"ImpostorLegacy-LICENSE.txt")
    # Preserve license/notice texts shipped by the installed libraries without copying binaries.
    for entry in Path(".haxelib").glob("*"):
        if not entry.is_dir(): continue
        for version in entry.iterdir():
            if not version.is_dir(): continue
            for file in version.iterdir():
                if file.is_file() and file.name.lower().startswith(("license","copying","notice")):
                    shutil.copyfile(file,notices/f"{entry.name}-{file.name}")
    # Lime copies signing *input* alongside Info.plist. A stray file in Contents/ is
    # interpreted as nested code. Use the actual upstream App Sandbox entitlement
    # for the outer signature; don't discard it or loosen security to get a launch.
    template=app/"Contents/Entitlements.plist"
    signing_input=args.report.parent/"macos-entitlements.plist"
    if template.is_file(): shutil.move(template,signing_input)
    require(signing_input.is_file(),"Lime signing entitlements are missing")
    expected_entitlements=plistlib.loads(signing_input.read_bytes())
    require(expected_entitlements.get("com.apple.security.app-sandbox") is True,
            "The original macOS App Sandbox entitlement is missing")
    bins=collect_deps(app,main,args.arch)
    for p in sorted(bins,key=lambda p:len(p.parts),reverse=True):
        if p!=main: cmd("codesign","--force","--sign","-",p)
    cmd("codesign","--force","--sign","-","--entitlements",signing_input,app)
    cmd("codesign","--verify","--strict","--deep",app)
    obtained=subprocess.check_output(["codesign","--display","--entitlements","-","--xml",str(app)],
                                     stderr=subprocess.DEVNULL)
    require(plistlib.loads(obtained)==expected_entitlements,"Signed entitlements differ from Lime's input")
    stats.update({"git_commit":git("rev-parse","HEAD").decode().strip(),"asset_tree_sha256":sha.hexdigest(),
                  "signed_entitlements":expected_entitlements, "target_architecture":args.arch, "main_slices":cmd("lipo",main,"-archs").split(), f"{args.arch}_mach_objects":len(bins),"standalone_vlc_interfaces_not_used":UNUSED_VLC, "inapplicable_simd_with_native_replacements":excluded_accelerators})
    args.report.write_text(json.dumps(stats,indent=2)+"\n")
    print(json.dumps(stats,indent=2))
if __name__=="__main__": main()
