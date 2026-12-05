"""Delete a `do ... end` block (column-0 `do`/`end`) that contains a marker line,
plus the contiguous comment header directly above it.
Usage: python _dev/cutblock.py FILE MARKER"""
import sys
p, marker = sys.argv[1], sys.argv[2]
raw = open(p, 'rb').read().decode('utf-8')
nl = '\r\n' if '\r\n' in raw else '\n'
lines = raw.split(nl)
hits = [i for i, l in enumerate(lines) if marker in l]
assert len(hits) == 1, f"marker hits: {len(hits)}"
i = hits[0]
s = i
while lines[s].rstrip() != 'do': s -= 1
e = i
while lines[e].rstrip() != 'end': e += 1
while s > 0 and lines[s-1].lstrip().startswith('--'): s -= 1
print(f"{p}: deleting lines {s+1}-{e+1}")
del lines[s:e+1]
open(p, 'wb').write(nl.join(lines).encode('utf-8'))
