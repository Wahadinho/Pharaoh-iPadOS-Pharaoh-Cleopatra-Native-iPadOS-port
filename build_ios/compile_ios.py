import os, glob, subprocess, hashlib
from concurrent.futures import ThreadPoolExecutor

sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"]).decode().strip()
flags = open("port/lift.flags").read().split()
base_cc = ["xcrun", "--sdk", "iphoneos", "clang", "-arch", "arm64", "-miphoneos-version-min=16.0", "-isysroot", sdk,
           "-std=gnu11", "-O2", "-w", "-fwrapv", "-fno-strict-aliasing",
           "-DEH32_STANDALONE", "-DRECOMP_MEM_BASE=g_mem_base"] + flags + [
           "-Iwork/port/gen", "-Ithird_party/pcrecomp/runtime/recomp32",
           "-Ithird_party/pcrecomp/runtime/win32hle", "-Iport", "-Ithird_party", "-Ithird_party/inno"]

os.makedirs("build_ios/obj", exist_ok=True)
sources = []
sources += sorted(glob.glob("work/lift/gen2/recomp_0*.c"))
for d in ["mss32", "mp3dec", "binkw32", "smackw32"]:
    sources += sorted(glob.glob(f"work/lift/dll/{d}/recomp_0*.c"))
sources += ["port/stubs.c", "port/coreaudio.c",
            "third_party/pcrecomp/runtime/win32hle/hle_path.c",
            "third_party/pcrecomp/runtime/win32hle/ole32.c",
            "third_party/pcrecomp/runtime/win32hle/advapi32.c",
            "third_party/pcrecomp/runtime/win32hle/pe_loader.c",
            "third_party/pcrecomp/runtime/win32hle/dsound.c",
            "work/port/gen/guest_mem.c", "work/port/gen/host_lite.c",
            "work/port/gen/module.c", "work/port/gen/kernel32_crt.c",
            "work/port/gen/kernel32.c", "work/port/gen/kernel32_ext.c",
            "work/port/gen/user32.c", "work/port/gen/ddraw.c",
            "work/port/gen/winmm.c", "work/port/gen/eh_mac.c", "work/port/gen/tables.c",
            "third_party/zip/zip.c", "third_party/inno/inno.c",
            "third_party/lzma/LzmaDec.c", "third_party/tinf/adler32.c",
            "third_party/tinf/crc32.c", "third_party/tinf/tinflate.c", "third_party/tinf/tinfzlib.c"]

def build_c(src):
    h = hashlib.md5(src.encode()).hexdigest()[:12]
    obj = f"build_ios/obj/{h}_{os.path.basename(src)}.o"
    if os.path.exists(obj) and os.path.getmtime(obj) >= os.path.getmtime(src):
        return None
    r = subprocess.run(base_cc + ["-c", src, "-o", obj], capture_output=True, text=True)
    if r.returncode != 0:
        return f"FAIL {src}:\n{r.stderr}"
    return None

with ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as ex:
    for err in ex.map(build_c, sources):
        if err:
            print(err)
            exit(1)

for msrc in ["port/main_ios.m", "port/screen_ios.m", "port/gdi.m"]:
    obj = f"build_ios/obj/{os.path.basename(msrc)}.o"
    r = subprocess.run(base_cc + ["-fobjc-arc", "-c", msrc, "-o", obj], capture_output=True, text=True)
    if r.returncode != 0:
        print(f"FAIL {msrc}:\n{r.stderr}")
        exit(1)

print("SVI IOS OBJEKTI USPESNO KOMPAJLIRANI!")
