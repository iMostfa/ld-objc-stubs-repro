# The Apple linker writes different files for the same link

## Summary

- **Fault:** Run the same link command two times. The two output files can
  have different bytes. The linker writes one of 2 versions, at random.
- **Where:** `ld-27106.1` in Xcode 27.2.
- **Correction:** Link with `-Wl,-objc_stubs_small`. 60 links gave 60 equal
  files.
- **Does not help:** `-Wl,-reproducible`.
- **Why it is important:** A build cache uses the hash of the file. A
  different file gives a cache miss, and tests run again.

## Run it

```sh
./repro.sh 60
```

You need only Xcode. The script compiles source files, then links the same
object files 60 times with each set of options. It takes about 30 seconds.

## Expected output

```
21 x 25a9782ccb87, 39 x e8f7fa9aee72   <- (default flags), 2 distinct
15 x 25a9782ccb87, 45 x e8f7fa9aee72   <- -Wl,-reproducible, 2 distinct
60 x bbe4a8eac6f6   <- -Wl,-no_fixup_chains, 1 distinct
60 x ca3a8d9963b6   <- -Wl,-objc_stubs_small, 1 distinct
```

Each line is one set of options. It shows the hash of the output file and
the number of links that gave that hash.

| Line | Result | Meaning |
|---|---|---|
| default flags | 2 hashes | The fault. |
| `-reproducible` | 2 hashes | The fault stays. |
| `-no_fixup_chains` | 1 hash | The fault stops. |
| `-objc_stubs_small` | 1 hash | The fault stops. This is the better correction. |

The counts `21` and `39` change each time. If the first line shows 1 hash,
run the script again with more links.

## Cause

The linker makes 2 pointer slots for `objc_msgSend`. The selector stubs read
one slot. Code from older compilers reads the other slot. The linker does
not always give the slots in the same sequence:

```
ldr x16, [x16, #0x270]   ; one version
ldr x16, [x16, #0x278]   ; the other version
```

The 2 slots contain the same address. Thus the 2 versions operate the same.
Only the bytes are different.

With `-objc_stubs_small`, the selector stubs do not read a slot. Only 1 slot
remains.

## Conditions

The fault occurs only when all of these are true:

| Condition | Result without it |
|---|---|
| Chained fixups (the default) | `-no_fixup_chains`: 1 hash in 60 links |
| 32-byte selector stubs (the default) | `-objc_stubs_small`: 1 hash in 60 links |
| Selector stubs and old style calls in one link | `DIRECT_EVERY=0`: 1 hash in 40 links |
| A Swift object file | 1 hash in 30 links |
| The Swift object file is first in the link command | Swift last: 1 hash in 40 links |
| About 80 Objective-C files | `FILES=40`: 1 hash in 40 links |

The last two conditions show that the fault is a race in the linker.

## Settings

| Variable | Default | Function |
|---|---|---|
| `FILES` | 80 | The number of Objective-C files. |
| `SELECTORS` | 100 | The number of messages in each file. |
| `DIRECT_EVERY` | 2 | Each second file uses old style calls. 0 means no files. |

## Not known

- The cause in the linker.
- The results with other Xcode versions and on other Macs. All tests used
  Xcode 27.2 on one Mac with 14 cores.
