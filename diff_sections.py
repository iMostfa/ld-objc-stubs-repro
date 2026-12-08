"""Prints how many bytes differ in each Mach-O section of two files."""
import subprocess
import sys

first, second = (open(path, "rb").read() for path in sys.argv[1:3])
sections, name, segment, size = [], None, None, 0
for line in subprocess.run(["xcrun", "otool", "-l", sys.argv[1]], capture_output=True, text=True).stdout.splitlines():
    words = line.split()
    if len(words) < 2:
        continue
    if words[0] == "sectname":
        name = words[1]
    elif words[0] == "segname" and name:
        segment = words[1]
    elif words[0] == "size" and name:
        size = int(words[1], 16)
    elif words[0] == "offset" and name:
        if int(words[1]):  # zero-fill sections have no bytes in the file
            sections.append((int(words[1]), size, f"{segment},{name}"))
        name = None

covered = 0
for offset, size, label in sections:
    count = sum(1 for index in range(offset, offset + size) if first[index] != second[index])
    covered += count
    if count:
        print(f"  {count:>7}  {label}")
total = sum(1 for a, b in zip(first, second) if a != b)
print(f"  {total - covered:>7}  outside sections (UUID, code signature)")
