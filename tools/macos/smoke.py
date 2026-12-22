#!/usr/bin/env python3
"""Launch via LaunchServices from a directory unrelated to the bundle; no system input control."""
from pathlib import Path
import hashlib, os, re, subprocess, sys, tempfile
app=Path(sys.argv[1]).resolve(); qa=Path(sys.argv[2]).resolve(); qa.mkdir(exist_ok=True)
def run(stage, marker, limit):
    stdout=qa/f"{stage}.log"; stderr=qa/f"{stage}.stderr"
    stdout.touch(); stderr.touch()
    failure=None
    with tempfile.TemporaryDirectory(prefix="Legacy launch ") as cwd:
        try:
            subprocess.run(["/usr/bin/open","-n","-W","--stdout",str(stdout),"--stderr",str(stderr),
                            str(app),"--args","--legacy-ci-"+stage],cwd=cwd,check=True,timeout=limit)
        except (subprocess.TimeoutExpired,subprocess.CalledProcessError) as e:
            failure=str(e)
    contents=stdout.read_text(errors="replace")+"\n"+stderr.read_text(errors="replace")
    print("\n".join(line for line in contents.splitlines() if "LEGACY_QA" in line),flush=True)
    if failure or marker not in contents:
        print("\n".join(line[:600] for line in contents.splitlines()[-35:]),flush=True)
        raise SystemExit(f"No verified {marker}; launch_error={failure}; see this run's QA logs.")
    return contents
one=run("smoke","LEGACY_QA_PLAY_OK",270)
for evidence in ("LEGACY_QA_VIDEO ","LEGACY_QA_RENDER ","LEGACY_QA_NOTE_HIT ","LEGACY_QA_STATE StoryMenuState","LEGACY_QA_STATE PlayState"):
    if evidence not in one: raise SystemExit("Missing "+evidence)
imagepath=re.search(r"^LEGACY_QA_FRAME=(.+)$",one,re.M)
if not imagepath: raise SystemExit("No gameplay frame")
image=Path(imagepath.group(1).strip())
if not image.is_file() or image.stat().st_size<2048: raise SystemExit("Empty gameplay frame")
(qa/"gameplay.png").write_bytes(image.read_bytes())
run("restore","LEGACY_QA_RESTORE_OK",100)
subprocess.run(["codesign","--verify","--strict","--deep",str(app)],check=True)
print("Closed and reopened the same signed bundle. First-run accessibility choice and the enabled DLC persisted.")
