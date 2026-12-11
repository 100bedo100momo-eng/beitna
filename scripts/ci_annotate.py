import sys

# Temporary CI diagnostic: packs a text file into a few multi-line annotations,
# because GitHub keeps only about 10 annotations per step.
data = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
chunks, cur, size = [], [], 0
for line in data:
    if size + len(line) > 3000 and cur:
        chunks.append(cur)
        cur, size = [], 0
    cur.append(line)
    size += len(line) + 1
if cur:
    chunks.append(cur)
for c in chunks[:9]:
    txt = "\n".join(c).replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    print("::error::" + txt)
print("::error::TOTAL_LINES=%d CHUNKS=%d" % (len(data), len(chunks)))
