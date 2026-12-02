# The legal framework this repository sits in

**This is not legal advice.** Nobody here is a lawyer. This file names the texts
that actually govern, links each one so you can read it rather than take this
project's word for it, and sets out the facts about this repository that anyone
can check. It does not tell you what is lawful for you to do.

> [!WARNING]
> **No wording in a repository makes a takedown impossible or "illegitimate".**
> Anyone may file a notice against anything, for any reason, true or not.
> GitHub acts on notices before any of it is tested. What a project can do is
> make a notice against it **unfounded on the facts** and be ready to say so
> through the one channel that exists. That is what this file is for. Any
> project promising you more than that is misleading you.

## Who is who, and under which law

| | |
|---|---|
| The title's rights | Rockstar Games, a label of **Take-Two Interactive Software, Inc.** — a United States company, New York |
| Xbox, the Series hardware, the GDK | **Microsoft** — United States. The PC GDK installs under its own [EULA](https://aka.ms/GDK_EULA) |
| The host | **GitHub, Inc.** — United States, a Microsoft subsidiary. Hosting is governed by its [Terms of Service](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service) |
| This repository's maintainer | France |

That mix matters. The repository is hosted in the United States by a US company
and the complainant is a US company, so **the process that reaches this project
is the American one**, whatever the maintainer's own country provides. French
and EU law describes what a person in France may do; it does not decide what
GitHub does with a notice.

## The process that actually applies

GitHub's [DMCA Takedown Policy](https://docs.github.com/en/site-policy/content-removal-policies/dmca-takedown-policy)
implements [17 U.S.C. § 512](https://www.law.cornell.edu/uscode/text/17/512).
Under it a notice is acted on first and contested afterwards, through a
**counter notice** under § 512(g)(3), for which GitHub publishes a
[guide](https://docs.github.com/en/site-policy/content-removal-policies/guide-to-submitting-a-dmca-counter-notice).

Read that guide before relying on any of this. A counter notice is a sworn
statement made under penalty of perjury, and filing one **consents to the
jurisdiction of a United States federal court**. It is not a form to send
lightly, and it is not something this file can do for you.

Separately, § 512(f) provides for liability where a notice knowingly and
materially misrepresents that material is infringing. It is not a shield; it is
a cause of action, and a hard one.

## The French and EU texts, and their real scope

France's interoperability provision is **article L122-6-1 of the Code de la
propriété intellectuelle**
([current text on Légifrance](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044365559),
as amended by Ordonnance n° 2021-1518 of 24 November 2021), which transposes
articles 5 and 6 of
[Directive 2009/24/EC](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX%3A32009L0024):

- **III** lets a lawful user observe, study or test a program's functioning to
  determine the ideas and principles underlying it.
- **IV** permits reproduction or translation of a program's code where that is
  indispensable to obtain the information needed to make an independently
  created program interoperate — on conditions: the information must not be used
  for other purposes, must not be given to others beyond what interoperability
  requires, and must not be used to develop a substantially similar program.
- Contract terms contrary to II, III and IV are void.

> [!IMPORTANT]
> **Do not read that as cover for this repository, because it does not apply to
> it.** wave64 decompiles nothing and translates no code. It is configuration
> values, two PowerShell scripts, a front end that calls them, and a 36-line
> patch that removes a platform gate in another GPL-licensed project. Article
> L122-6-1 IV is about decompilation, so it bears on the *runtimes* wave64
> drives — none of which are in this repository — and not on wave64 itself.
>
> The exception is also narrower than it is often quoted as being. In
> [TJ Paris, 28 September 2021](https://www.legifrance.gouv.fr/juri/id/JURITEXT000044901007)
> decompilation carried out to reach source code rather than to obtain
> interoperability information was held to breach the article, and in
> [Cass. civ. 1, 20 October 2011](https://www.legifrance.gouv.fr/juri/id/JURITEXT000024701253/)
> a migration that replaced one program with another was not justified by
> interoperability. Anyone relying on it needs their own lawyer, not a README.

Nothing in this section says anything about whether you may lawfully possess or
use a copy of a title. That question is yours, it depends on where you are and
how you obtained it, and this project neither answers it nor supplies you with
anything to make it moot.

## The facts about this repository, which are checkable

The strongest thing here is not an argument; it is that the central claim can be
tested by a stranger in one command.

- **It contains nothing from a title and nothing derived from one** — no code,
  assets, data, dump, SDK material or executable, and no shader cache, pipeline
  book or warm ledger, which are title code transformed. See `DISCLAIMER.md`.
- **Three mechanisms keep it that way**: `.gitignore` by name and pattern,
  `scripts/check.ps1`, which exits non-zero on a single match, and the release
  workflow, which refuses to package if the check fails.
- **Each release carries a dated record of that check**, written by GitHub's own
  runner rather than asserted here, naming the commit and the number of tracked
  files it searched. Evidence made before any dispute, by a third party's
  machine, is worth more than a statement made after one.
- **It hosts no runtime and fetches none**, and it cannot obtain a title for
  you. Without a runtime and your own copy, nothing here does anything; the
  scripts stop and name what is missing.
- **Its licence is an obligation, not a shield.** The work derives from
  GPL-3.0-or-later projects, so it carries those terms because the GPL requires
  it. See `NOTICE.md`, whose attribution entries stay even for repositories
  GitHub no longer serves: attribution does not lapse because a repository was
  taken down.

## What this file does not do

It does not prevent a notice. It does not promise an outcome. It does not make
the project's base runtime available again — as of 2 December 2026 that
repository answers HTTP 451, and this project will not send you to a mirror of
it. And it does not tell you that any of this is lawful where you are. It tells
you which texts govern, where to read them, and which of this project's claims
you can verify without trusting it.
