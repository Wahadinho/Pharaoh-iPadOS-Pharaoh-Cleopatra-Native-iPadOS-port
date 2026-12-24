"""Write work/host/imports.inc: every import of Pharaoh.exe, as { address of its slot, "dll!name" }, and the image's sections."""
import os, pefile
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); pe = pefile.PE(f'{R}/original/game/Pharaoh.exe'); B = pe.OPTIONAL_HEADER.ImageBase
os.makedirs(f'{R}/work/host', exist_ok=True)
with open(f'{R}/work/host/imports.inc', 'w') as f:
    for d in pe.DIRECTORY_ENTRY_IMPORT:
        for i in d.imports: f.write(f'{{ 0x{i.address:X}, "{d.dll.decode().lower()}!{(i.name or b"#%d" % i.ordinal).decode()}" }},\n')
with open(f'{R}/work/host/sections.inc', 'w') as f:
    for s in pe.sections: f.write(f'{{ 0x{B + s.VirtualAddress:X}, 0x{s.PointerToRawData:X}, 0x{min(s.SizeOfRawData, s.Misc_VirtualSize):X} }},\n')
