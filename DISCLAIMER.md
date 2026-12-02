# What this repository is, and is not

This exists because the question is reasonable to ask, and because the answer
should be checkable rather than asserted.

## It contains no game material

No title code. No assets. No data. No dump. No console SDK material. No
executable from any title.

It also contains nothing **derived** from a title. That distinction matters,
because a runtime's cache is derived material even though it is produced on
your own machine: `known-pipelines.bin` is a record of the pipelines a title
asked for, `known-shaders.bin` and the `shaders` folder hold its shaders after
translation. None of those are here, and three separate mechanisms keep it
that way:

- `.gitignore` excludes them by name and by pattern.
- `scripts/check.ps1` fails if any appear in the tree.
- `.github/workflows/release.yml` refuses to package a release if any are
  found, and the check runs before the archive is built.

Any of those can be run or read by anyone. The check is not a claim; it is a
script that exits non-zero.

## What it is

A set of configuration values and two PowerShell scripts that pass them to a
separate program, plus a small front end that calls those scripts, plus one
patch file.

The patch is 36 lines. It changes a single condition in one source file of
another project, so that a memory mechanism already present in that project
and already correct for Windows is no longer gated to Wine. It adds no
capability that project did not have; it removes a platform gate on an
existing one.

## What it requires, and does not supply

A separate runtime, which this repository does not contain, does not host and
does not fetch. And your own copy of a title, which this repository does not
contain, does not host, does not fetch and cannot obtain for you.

Without both, nothing here does anything at all. The scripts stop and say
which one is missing.

## Why no permissive licence was chosen

This work is derived from GPL-3.0-or-later projects (see `NOTICE.md`). The GPL
requires derivative works to carry the same terms. Relicensing it would
infringe the copyright of those authors, so GPL-3.0-or-later is not a
preference here; it is an obligation.

Separately: a licence governs the terms of **this** work. It has no bearing on
anyone else's copyright, and therefore none on whether a notice is filed about
anyone else's work. No licence provides protection of that kind, and a
repository claiming otherwise would be misleading its readers.

## Which law, and the process that applies

`LEGAL.md` names the texts and links each one: GitHub's DMCA policy and
17 U.S.C. § 512, which is the process that reaches a repository hosted in the
United States by a US company at the request of a US company, whatever the
maintainer's own country provides; and France's article L122-6-1 of the Code de
la propriété intellectuelle with Directive 2009/24/EC, together with the reason
its interoperability exception does not apply to this repository — wave64
decompiles nothing, so that provision bears on the runtimes it drives.

It is not legal advice, and it does not claim a notice would be impossible or
illegitimate. It says which texts govern, where to read them, and which of this
project's claims can be verified without trusting it.
