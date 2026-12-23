"""The licences of everything the installer carries that isn't ours, as one text: licences.py <the Python packages' folder> <innoextract's licence>
<Boost's licence>."""
import glob, os, sys
site, inno, boost = sys.argv[1:]; parts = []; read = lambda f: open(f, errors='replace').read().strip()
def add(title, body): parts.append(title + '\n' + '-' * 80 + '\n' + body)
def text(folder): return read(sorted(f for f in glob.glob(folder + '/**/*', recursive=True) if os.path.basename(f).upper().startswith(('LICENSE', 'COPYING')))[0])
for f in ['LICENSE', 'NOTICE'] + sorted('LICENSES/' + n for n in os.listdir('third_party/pcrecomp/LICENSES')): add('pcrecomp, https://github.com/sp00nznet/pcrecomp: ' + f, read('third_party/pcrecomp/' + f))
for n in ('capstone', 'pefile'): add(n, text(glob.glob(f'{site}/{n}-*.dist-info')[0]))
add('innoextract 1.9, https://constexpr.org/innoextract/', read(inno)); add('Boost, https://www.boost.org (in innoextract)', read(boost))
add('liblzma, https://tukaani.org/xz/ (in innoextract)', '0BSD: permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted.')
print("The installer carries these projects, each under its own licence. Pharaoh itself is not in it.\n")
print(('\n\n' + '=' * 80 + '\n').join(parts))
