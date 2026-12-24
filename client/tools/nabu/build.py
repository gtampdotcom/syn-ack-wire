"""tools/nabu/build.py -- the SYN-ACK WIRE client for the NABU PC: the Adam's
(src/adam, the same TMS9918A), its interrupt, keyboard, sound chip and
network the NABU's (src/nabu: frame.asm, input.c, sn.c, net_rn.c over a TCP
socket the NABU Internet Adapter makes). z88dk +nabu with zsdcc, as the Adam
build, but without -SO3 (its peephole rules have deleted volatile reads in
NABU programs). No make needed; run from client/:

    python tools/nabu/build.py            build/nabu/syn-ack-wire.nabu (a copy in c:\\nabu\\local, if it exists)
    LOCAL_DIR=dir                         the copy goes there instead
    XFLAGS=-D...                          more compiler flags

The generated headers are made as the Makefile makes them: the protocol and
theme tables, the title art, the NES font and the help pages (help/nabu:
the Adam's, with the NABU's keys). The server is config.h's URL, the public
one; src/nabu/game_nabu.c and main_nabu.c are src/common/game.c with the
Adam's SAY_MAXBUY and main.c with the NABU's QUIT_ASK
(zcc hands -D values on through a shell: no strings there)."""
import glob
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))   # client/
Z88DK = os.environ.get("Z88DK_DIR", "c:\\z88dk\\")
B = os.path.join(ROOT, "build", "nabu")
PY = sys.executable
QR = os.environ.get("QR_URL", "HTTPS://SYN-ACK-WIRE.FLY.DEV")
NAME = "syn-ack-wire"
MAX_NABU = 60401


def run(cmd, out=None):
    print("  " + " ".join(cmd[-1:]) if not out else "  > " + out)
    if out:
        with open(os.path.join(ROOT, out), "w", newline="\n") as f:
            r = subprocess.run(cmd, cwd=ROOT, stdout=f)
    else:
        r = subprocess.run(cmd, cwd=ROOT)
    if r.returncode:
        sys.exit("build.py: failed: " + " ".join(cmd))


def main():
    os.environ["ZCCCFG"] = os.path.join(Z88DK, "lib", "config") + os.sep
    os.environ["PATH"] = os.path.join(Z88DK, "bin") + os.pathsep + os.environ["PATH"]
    shutil.rmtree(B, ignore_errors=True)
    os.makedirs(B)
    run([PY, "../tools/gen_proto.py", "h"], "src/common/proto_tab.h")
    run([PY, "../tools/gen_theme.py", "c"], "src/common/theme_tab.h")
    run([PY, "tools/title_art.py", "n", "0", "src/atari/title4.atascii"], "src/nabu/title_art.h")
    run([PY, "tools/font_nes.py", "src/nes/font.txt"], "src/nes/font.h")
    run([PY, "tools/help_nes.py", "--rows", "24", "--top", "0", "--qr", QR, "build/nabu/help_pages.h"]
        + sorted(glob.glob(os.path.join(ROOT, "help", "nabu", "screen", "HELP*.TXT"))))
    cflags = ["+nabu", "-compiler=sdcc", "-vn", "-Ibuild/nabu", "-Isrc/nabu",
              "-D__fastcall__=", "-DDISPLAY_IDLE=1", "-DNARROW_SAYS=1", "-DQUIT_TO_OS=1",
              "-DNABU_TCP_NETWORK"] + os.environ.get("XFLAGS", "").split()
    objs = []
    srcs = ["src/common/proto.c"] + \
        ["src/nabu/" + f for f in sorted(os.listdir(os.path.join(ROOT, "src", "nabu")))
         if f.endswith((".c", ".asm"))]
    for s in srcs:
        o = os.path.join(B, s.replace("/", "_").rsplit(".", 1)[0] + ".o")
        if s.endswith(".asm"):
            cmd = ["zcc", "+nabu", "-c", "-o", o, s]
        else:
            cmd = ["zcc"] + cflags + ["-c", "-o", o, s]
        run(cmd)
        objs.append(o)
    out = os.path.join(B, NAME + ".nabu")
    run(["zcc", "+nabu", "-compiler=sdcc", "-vn", "-m",
         "-pragma-define:CRT_INITIALIZE_BSS=1", "-pragma-define:CRT_ENABLE_STDIO=0",
         "-pragma-define:CLIB_DEFAULT_SCREEN_MODE=-1", "-pragma-define:CLIB_EXIT_SCREEN_MODE=-1",
         "-pragma-redirect:fputc_cons=l_ret", "-create-app"] + objs + ["-o", out])
    size = os.path.getsize(out)
    print("%s.nabu: %d bytes" % (NAME, size))
    if size > MAX_NABU:
        sys.exit("build.py: over the %d bytes a .nabu can be" % MAX_NABU)
    local = os.environ.get("LOCAL_DIR", r"c:\nabu\local")
    if os.path.isdir(local):
        shutil.copyfile(out, os.path.join(local, NAME + ".nabu"))
        print("Copied to " + local)


if __name__ == "__main__":
    main()
