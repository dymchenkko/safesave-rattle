# safesave

**A small Linux tool that saves to a file and is proven never to leave it half-written.**

```
sort contacts.csv | safesave contacts.csv
```

It's written in [Rattle](https://github.com/anthropics/rattle), the programming language Anthropic released on 17 December 2026. Before it builds a program, Rattle checks that the code keeps the promises written next to it, for every possible input. If Rattle can't prove a promise, it won't build the program at all.

## The problem: saving a file is easy to get wrong

Saving looks simple, but three everyday things can destroy the file you're saving to:

1. **The `>` trap.** `sort contacts.csv > contacts.csv` gives you an empty file. The shell empties `contacts.csv` before `sort` has read it. It catches beginners and experts alike.
2. **The disk fills up halfway.** The old contents are already gone, and the new ones never finish arriving.
3. **The power goes off right after a save.** In 2009, people using the new ext4 file system on Linux found that files their apps had just saved were empty after a crash ([Launchpad bug 317781, "Ext4 data loss"](https://bugs.launchpad.net/ubuntu/+source/linux/+bug/317781)). The apps saved by swapping in a new file without first asking the system to put it on the disk.

The safe way to save is known:
1. Write everything to a new file.
2. Force it onto the disk.
3. Close it.
4. Only then swap it in place of the old one, in a single step.

The hard part is being sure a program really does those steps, in that order, every time, including when something fails halfway.

## What safesave does

| Step | What happens |
|---|---|
| 1 | It writes your input to a new file next to yours, `FILE.safesave`. The file must not exist already. |
| 2 | It stops if any write fails or is cut short. |
| 3 | It asks Linux to put the new file on the disk (`fsync`), and checks that this worked. |
| 4 | It closes the new file, and only then swaps it in place of `FILE` (a `rename`, which happens in one step). |
| ✗ | If anything fails, it deletes `FILE.safesave` and leaves `FILE` exactly as it was. |

## What Rattle proved

The promise is in [`safesave/specs/Lib.antt`](safesave/specs/Lib.antt). It's about every request (system call) that the program sends to Linux. In plain words:

- **It never opens, empties or writes to your file.** The only request that names your file is the final swap.
- **The swap comes only after the new file was forced onto the disk successfully, and then closed.**
- **It opens only a brand-new file**, so it can't overwrite another save that's still in progress.
- **It writes only bytes it has read from its input.**

Promises can be written too weakly, so this project also has three versions with real bugs. **Each one makes the same promise and has the same proof.** Only the program differs, by one or two lines, and Rattle must refuse each one:

| Version | The bug | Rattle's answer |
|---|---|---|
| [`safesave`](safesave/src/main.rt) | none | ✅ **Proven**, and built |
| [`broken/opens-your-file`](broken/opens-your-file/src/main.rt) | Writes straight into your file, as `>` does | ❌ Refused. It can't find proof that the file it opens is brand new: `has no field create_new` |
| [`broken/renames-before-sync`](broken/renames-before-sync/src/main.rt) | Swaps before forcing the file onto the disk: the 2009 ext4 pattern | ❌ Refused. At the swap, nothing shows the file was forced onto the disk: `has no field sync_all` |
| [`broken/ignores-failed-sync`](broken/ignores-failed-sync/src/main.rt) | Checks the wrong way round, and swaps only if forcing to disk *failed* | ❌ Refused. Nothing shows that forcing to disk succeeded: `has no field in-Ok-sync_all` |

Anthropic's own test programs are checked the same way. For example, their file-replacing example must fail with ``has no field `sync_all` `` when it renames before syncing.

Every push runs these checks on GitHub's free Linux machines ([`check.yml`](.github/workflows/check.yml)). They also confirm that the broken versions really share the real one's promise and proof.

## It works on real files

The same check runs the finished program on real files ([`scripts/demo.sh`](scripts/demo.sh)):

```
1. The trap: sorting a file back into itself with >
   ✅ the shell emptied contacts.txt before sort could read it: 0 bytes left
2. The same with safesave
   ✅ contacts.txt is sorted: Alice Bob Carol
   ✅ no leftover file
3. The disk fills up halfway through saving
   ✅ with >, copy.txt is now 61440 bytes of zeros: the settings are gone
   ✅ safesave stopped with status 1
   ✅ settings.txt still says: important settings
   ✅ no leftover file, and the disk has room again
4. Another save into the same file is already under way
   ✅ safesave refused (status 1), and left both files alone
5. Saving a big file
   ✅ 50 MB saved and identical, in .299 s, sync to the disk included
6. No file named
   ✅ status 2
```

## Why Rattle

Tests try some situations. A disk that fills up at exactly the wrong moment, or a check that's the wrong way round on a path that rarely runs, slips through easily. Rattle's proof covers every run. Two things suit it to this job:

- **Its promises can be about what a program asks the operating system to do, and in what order.** "Never swap before the file is on the disk" is exactly that kind of promise.
- **The proof carries down to the finished program.** The part of Rattle's compiler that turns checked code into the program that runs is itself proven to keep the promise. Most proof tools stop at the source code and trust an ordinary compiler for the rest.

For comparison: the well-known `sponge` tool (moreutils 0.70) also avoids the `>` trap, but it never calls `fsync` to force the file onto the disk. When its temporary file is on a different disk from yours (by default it uses `/tmp`), it falls back to emptying your file and copying into it ([source](https://sources.debian.org/src/moreutils/0.70-1/sponge.c/)). It does keep your file's permissions, which safesave doesn't (see below).

## What this does not show

Please read this before relying on it.

- **Rattle is a research preview.** Anthropic says it isn't security audited or maintained, and isn't for production. This is an experiment, not a finished product.
- **The proof is about requests to Linux, on Rattle's model of Linux.** It can't prove what the disk hardware does. A drive that claims to have saved data when it hasn't can still lose it.
- **It doesn't force the folder to disk after the swap.** A crash right after the swap can bring back the *old* file. You get the old file or the new one, never a half-written one.
- **It isn't proven that the new file holds exactly your input.** It's proven that every write sends only bytes it read. The test above checks that a 50 MB copy is identical.
- **The new file doesn't keep the old one's permissions or owner,** and if `FILE` is a symbolic link, the link is replaced by a file.
- **If the command before the `|` fails, safesave saves whatever it was given**, even nothing. That's how pipes work.
- **If safesave is killed partway**, `FILE.safesave` is left behind. Your file is untouched.
- **What Rattle trusts.** Rattle's proof checker, the part of the compiler that reads source code, and its model of x86 and Linux are trusted, not proven ([Rattle's threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md)).
- **The checks use a prebuilt copy of Rattle**, because building Rattle itself takes 4 to 6 hours and 32 GB of memory. It's [Decryptu/rattle-prebuilt](https://github.com/Decryptu/rattle-prebuilt), built from Anthropic's commit `3237c149`. Every run checks the download's fingerprint, and a separate job compares all 59,151 of its source files with Anthropic's.
- **Linux on x86-64 only**, as with everything Rattle builds today.

## Try it

You need a Linux x86-64 computer. Download `safesave-linux-x86_64` from the latest successful run on the [Actions page](../../actions), then:

```
chmod +x safesave
sort contacts.csv | ./safesave contacts.csv
```

It exits with status 0 if the file was saved, 1 if nothing changed, and 2 if no file was named.

To check the proofs yourself, fork this repository. GitHub runs them on every push. A first run takes about 10 minutes and later runs about 2.

## Files

```
safesave/src/main.rt         the program (about 130 lines)
safesave/specs/Lib.antt      the promise
safesave/proofs/             the proof that the program keeps it
broken/*/                    three versions with bugs, which Rattle must refuse
scripts/demo.sh              the real-file test
```

The program builds on Anthropic's example programs `save`, `replace/durable` and `cp/named` from Rattle's own tests.

The code is under the Apache License 2.0, as are Anthropic's examples it adapts.
