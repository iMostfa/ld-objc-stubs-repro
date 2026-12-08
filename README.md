# The Apple linker writes different files for the same link

## Summary

- **Fault:** Run the same link command two times. The two output files can
  have different bytes. The linker writes one of 2 versions, at random.
- **Where:** `ld-27106.1` in Xcode 27.2.
- **Correction:** Link with `-Wl,-objc_stubs_small`. 60 links gave 60 equal
  files.
- **Does not help:** `-Wl,-reproducible`.
- **Trigger:** One link has new Objective-C code, Objective-C code from an
  older compiler, and Swift code. Refer to "What triggers the fault".
- **Why it is important:** A build cache uses the hash of the file. A
  different file gives a cache miss, and tests run again.

## What triggers the fault

The fault occurs only when all 6 of these are true in one link. If one is
not true, the linker writes the same file each time.

| # | Trigger | Result without it |
|---|---|---|
| 1 | The linker uses chained fixups. This is the default. | `-no_fixup_chains`: 1 hash in 60 links |
| 2 | The linker writes 32-byte selector stubs. This is the default. | `-objc_stubs_small`: 1 hash in 60 links |
| 3 | Some object files call selector stubs (Xcode 14 and later), and some object files read `objc_msgSend` directly (older compilers, or `-fno-objc-msgsend-selector-stubs`). | `DIRECT_EVERY=0`: 1 hash in 40 links |
| 4 | The link has a Swift object file. | 1 hash in 30 links |
| 5 | The Swift object file is before the Objective-C object files in the link command. | Swift last: 1 hash in 40 links |
| 6 | The link has about 80 Objective-C files of this size. | `FILES=40`: 1 hash in 40 links. `FILES=128`: 2 hashes, but 1 time in 80 links. |

Triggers 5 and 6 show that the fault is a race between threads in the
linker.

In a real project, trigger 3 is the usual one: a prebuilt library from an
older compiler, linked together with new Objective-C code and Swift code.

## Run it

```sh
./repro.sh 60
```

You need only Xcode. The script compiles the files in `Sources`, then links
the same object files 60 times with each set of options. It takes about 30 seconds.

## What the script prints

This is the real output of the linker. It is not the correct output.

```
21 x 25a9782ccb87, 39 x e8f7fa9aee72   <- (default flags), 2 distinct
15 x 25a9782ccb87, 45 x e8f7fa9aee72   <- -Wl,-reproducible, 2 distinct
60 x bbe4a8eac6f6   <- -Wl,-no_fixup_chains, 1 distinct
60 x ca3a8d9963b6   <- -Wl,-objc_stubs_small, 1 distinct
```

Each line is one set of options. It shows the hash of the output file and
the number of links that gave that hash.

A correct linker gives 1 hash on each line, because the input does not
change:

```
60 x <hash>   <- (default flags), 1 distinct
60 x <hash>   <- -Wl,-reproducible, 1 distinct
```

| Line | Result | Correct? |
|---|---|---|
| default flags | 2 hashes | No. This is the fault. |
| `-reproducible` | 2 hashes | No. The fault stays. |
| `-no_fixup_chains` | 1 hash | Yes. |
| `-objc_stubs_small` | 1 hash | Yes. This is the better correction. |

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

## Files

| Path | Content |
|---|---|
| `Sources/ObjC/objc_N.m` | 128 files. Each file sends 100 different Objective-C messages. |
| `Sources/JSON.swift` | 9 lines of Swift that call `JSONSerialization`. |
| `repro.sh` | Compiles, links and counts the hashes. |
| `diff_sections.py` | Shows the sections that are different between the 2 versions. |

## Settings

| Variable | Default | Function |
|---|---|---|
| `FILES` | 80 | The number of Objective-C files to use. The maximum is 128. |
| `DIRECT_EVERY` | 2 | Each second file uses old style calls. 0 means no files. |

## Not known

- The cause in the linker.
- The results with other Xcode versions and on other Macs. All tests used
  Xcode 27.2 on one Mac with 14 cores.
