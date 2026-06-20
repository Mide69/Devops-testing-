# Security in DevOps — A Hands-On Guide (a.k.a. DevSecOps 101)

> **Who this is for:** a junior DevOps / cloud engineer who can use `git` and the
> terminal, but has never wired security scanning into a pipeline before.
>
> **What you'll end up with:** a real, runnable project where insecure code is
> caught automatically — on your laptop, in CI, and before deployment — and an
> understanding of *why* each piece exists, not just *how* to copy-paste it.
>
> **How to use this doc:** read top to bottom once, then do the
> [hands-on exercise](#7-the-exercise-turn-the-pipeline-from-red-to-green).
> Every command is explained before you run it.

---

## Table of contents

1. [The big idea: why security belongs in the pipeline](#1-the-big-idea-why-security-belongs-in-the-pipeline)
2. [The five kinds of security check (and the tools)](#2-the-five-kinds-of-security-check-and-the-tools)
3. [What's in this project](#3-whats-in-this-project)
4. [Prerequisites — installing your toolbox](#4-prerequisites--installing-your-toolbox)
5. [Gate 1 — security on your laptop (pre-commit)](#5-gate-1--security-on-your-laptop-pre-commit)
6. [Gate 2 — security in CI (GitHub Actions)](#6-gate-2--security-in-ci-github-actions)
7. [The exercise: turn the pipeline from RED to GREEN](#7-the-exercise-turn-the-pipeline-from-red-to-green)
8. [Gate 3 — making the checks actually block deploys](#8-gate-3--making-the-checks-actually-block-deploys)
9. [Reading a scanner's output without panicking](#9-reading-a-scanners-output-without-panicking)
10. [Where to go next](#10-where-to-go-next)
11. [Glossary](#11-glossary)

---

## 1. The big idea: why security belongs in the pipeline

Imagine two ways a security problem gets found:

- **The old way:** you build the whole app, ship it, and three months later a
  security team (or an attacker) finds a hardcoded password in the code. Now you
  have to track down who added it, rotate the credential, redeploy, and write an
  incident report. Expensive, stressful, public.
- **The DevSecOps way:** the moment you *type* that password and try to commit it,
  a tool on your laptop says "nope" and refuses the commit. It never even reaches
  GitHub. Cheap, private, five seconds.

That difference — catching problems **as early as possible** — is the single most
important concept in this whole guide. It has a name:

### "Shift left"

Picture your software's life as a timeline running left → right:

```
   write code  →  commit  →  open PR  →  merge  →  build  →  deploy  →  running in prod
   (earliest, cheapest to fix)  ............................  (latest, most expensive to fix)
```

"Shift left" means: **move your security checks as far to the left as you can.**
The same bug costs minutes to fix while you're typing it, and potentially a
company-ending breach once it's live. So we put checks at every stage, with the
strictest, fastest ones earliest.

### DevSecOps in one sentence

> DevSecOps = building security checks **into the normal pipeline** so they run
> automatically on every change, instead of bolting security on at the end as a
> manual gate.

The key word is **automatically**. A security rule that depends on a human
remembering to run a tool will eventually be forgotten. A rule baked into
`git commit` and into CI runs every single time, for every engineer, forever.

### The three gates we'll build

This project enforces security at three points. Think of each as a gate a change
must pass through:

```
   GATE 1: YOUR LAPTOP        GATE 2: PULL REQUEST (CI)         GATE 3: BEFORE DEPLOY
 ┌──────────────────────┐   ┌───────────────────────────┐   ┌─────────────────────┐
 │  pre-commit hook      │   │  GitHub Actions workflow  │   │  build the container │
 │  runs on `git commit` │──►│  runs on every push / PR  │──►│  scan the image, and │
 │                       │   │                           │   │  only deploy if all  │
 │  • gitleaks (secrets) │   │  • gitleaks  (secrets)    │   │  prior gates passed  │
 │  • bandit   (SAST)    │   │  • bandit    (SAST)       │   │                      │
 │                       │   │  • pip-audit (deps)       │   │  • trivy (image CVEs)│
 │  Fast feedback, but   │   │  • checkov   (IaC)        │   │                      │
 │  a dev can skip it.   │   │  • trivy     (image)      │   │  The non-skippable   │
 │                       │   │                           │   │  final guard.        │
 └──────────────────────┘   └───────────────────────────┘   └─────────────────────┘
        seconds                    1–3 minutes                    part of deploy
```

**Why three gates and not just one?**

- **Gate 1 (laptop)** gives you feedback in *seconds*, but a developer can bypass
  it (`git commit --no-verify`). So it's a convenience, not a guarantee.
- **Gate 2 (CI)** runs on GitHub's servers where nobody can skip it. This is the
  real enforcement layer — if you make these checks *required* (section 8),
  broken code physically cannot merge.
- **Gate 3 (deploy)** scans the actual built artifact (the container image),
  which can contain vulnerabilities that aren't in *your* code at all — they come
  from the base image and OS packages. This is your last line of defence.

Defence in depth: if something slips past one gate, the next one catches it.

---

## 2. The five kinds of security check (and the tools)

There are five distinct *categories* of thing that can be insecure. Each needs a
different kind of scanner, because they look at different things. Learn the
categories first — the specific tools are interchangeable, but the categories are
universal across every language and cloud.

| # | Category | What it inspects | The question it answers | Tool we use |
|---|----------|------------------|--------------------------|-------------|
| 1 | **Secret scanning** | your text/code | "Did someone hardcode a password or API key?" | **gitleaks** |
| 2 | **SAST** (Static Application Security Testing) | your source code | "Does my own code have insecure patterns (SQL injection, `eval`, …)?" | **bandit** |
| 3 | **SCA** (Software Composition Analysis) | your dependencies | "Do the libraries I import have known vulnerabilities (CVEs)?" | **pip-audit** |
| 4 | **IaC scanning** (Infrastructure as Code) | your Terraform/Docker config | "Is my cloud config misconfigured (e.g. an unencrypted, public S3 bucket)?" | **checkov** |
| 5 | **Container/image scanning** | the built Docker image | "Does the OS + packages inside my image have known CVEs?" | **trivy** |

A useful mental model:

- **SAST** = "is the code *I wrote* unsafe?"
- **SCA** = "is the code *I borrowed* unsafe?"
- **Image scanning** = "is the *box I'm shipping it in* unsafe?"
- **Secret scanning** = "did I accidentally leave a *key under the doormat*?"
- **IaC scanning** = "is the *house I'm building in the cloud* left unlocked?"

> **You don't have to memorise the tool names.** In a job you might use Snyk,
> Semgrep, Trivy, Checkov, tfsec, Grype, TruffleHog, or a paid platform like
> Prisma Cloud. They all fall into these same five buckets. Understand the
> buckets and you can pick up any tool.

---

## 3. What's in this project

A deliberately tiny Python web app, with **six planted security flaws** so the
scanners have something real to find. Every flaw is marked with a `DEMO-FLAW`
comment — search the repo for that string to find them all.

```
.
├── app/
│   ├── main.py            # tiny Flask web app — contains flaws #1, #2, #3
│   └── requirements.txt   # Python dependencies — contains flaw #4
├── infra/
│   └── s3.tf              # example Terraform — contains flaw #6
├── Dockerfile             # how we package the app — contains flaw #5
├── .pre-commit-config.yaml# GATE 1 config (laptop hook)
├── .github/workflows/
│   └── security.yml       # GATE 2 + GATE 3 config (CI pipeline)
├── Makefile               # shortcuts to run every scanner locally
└── README.md              # you are here
```

The planted flaws and which scanner catches each:

| Flaw | Where | What's wrong | Caught by |
|------|-------|--------------|-----------|
| #1 | `app/main.py` | a hardcoded AWS secret key | gitleaks + bandit |
| #2 | `app/main.py` | SQL injection (building a query with string formatting) | bandit |
| #3 | `app/main.py` | `eval()` on user input = remote code execution | bandit |
| #4 | `app/requirements.txt` | `Flask==2.0.0`, an old version with known CVEs | pip-audit |
| #5 | `Dockerfile` | container runs as `root` | checkov + trivy |
| #6 | `infra/s3.tf` | S3 bucket with no encryption and no public-access block | checkov |

> **Important:** these flaws are intentional teaching examples. Never copy this
> app's `main.py` into anything real — it's a museum of what *not* to do.

---

## 4. Prerequisites — installing your toolbox

You need: **Python 3.12+**, **Git**, and **Docker** (Docker only for the image
scan — you can skip it and still do most of the exercise).

Check what you have:

```bash
python --version     # need 3.12+
git --version
docker --version     # optional, for the container-scanning part
```

Now install the scanners. We'll install the Python-based ones with `pip`:

```bash
pip install bandit pip-audit pre-commit checkov
```

**What each package is — and why we're installing it:**

- `bandit` — our **SAST** scanner. Reads Python source and flags insecure
  patterns. We need it for flaws #2 and #3.
- `pip-audit` — our **SCA** scanner. Checks `requirements.txt` against a
  database of known-vulnerable package versions. Needed for flaw #4.
- `pre-commit` — the *framework* that runs Gate 1 hooks. It's not a scanner
  itself; it's the thing that *runs* scanners automatically on `git commit`.
- `checkov` — our **IaC** scanner. Reads Terraform and Dockerfiles and flags
  cloud misconfigurations. Needed for flaws #5 and #6.

Two scanners are *not* pip packages and are installed separately:

- **gitleaks** (secret scanning) — a standalone binary.
  - macOS: `brew install gitleaks`
  - Windows: `winget install gitleaks` (or `choco install gitleaks`)
  - Linux / anything: download from <https://github.com/gitleaks/gitleaks/releases>
  - *Note:* you don't strictly need it installed locally for the exercise — the
    `pre-commit` hook downloads it for you, and CI has its own copy.
- **trivy** (image scanning) — also a standalone binary, only needed if you want
  to run the container scan locally.
  - macOS: `brew install trivy`
  - Windows: `winget install AquaSecurity.Trivy`
  - Linux: see <https://aquasecurity.github.io/trivy>

> **Why are some tools pip packages and others standalone binaries?** No deep
> reason — it's just how each project chose to ship. In real life you rarely
> install these by hand on your laptop anyway; CI installs them fresh each run
> (you'll see exactly how in `security.yml`). Installing locally here is purely
> so you can *see and feel* what CI does.

---

## 5. Gate 1 — security on your laptop (pre-commit)

**Goal of this gate:** catch the most embarrassing mistakes (leaked secrets,
obviously unsafe code) *before they ever leave your machine*, with feedback in
seconds.

### What is `pre-commit`?

Git has built-in "hooks" — scripts it can run automatically at certain moments.
A **pre-commit hook** runs right when you type `git commit`, *before* the commit
is actually recorded. If the hook exits with an error, the commit is aborted.

The `pre-commit` tool (the one we pip-installed) is a popular framework that makes
these hooks easy to configure with a single YAML file. Ours is
[`.pre-commit-config.yaml`](.pre-commit-config.yaml) — open it and read along.

It declares three things to run on every commit:

```yaml
- gitleaks   # secret scanning — abort the commit if a credential is found
- bandit     # Python SAST — abort if insecure code patterns are found
- a few hygiene checks (trailing whitespace, huge files, broken YAML)
```

### Turn it on

```bash
pre-commit install
```

**What this command actually does:** it writes a small script into
`.git/hooks/pre-commit` in your local clone. From now on, every `git commit` in
this repo automatically runs the checks first. You only do this once per clone.

> **Why "once per clone" and not "once ever"?** Git hooks live inside the
> `.git/` folder, which is *not* committed to the repo. So each person who clones
> the repo must run `pre-commit install` themselves. This is exactly why we
> *also* enforce the same checks in CI (Gate 2) — we can't trust that every
> developer remembered to set up their laptop.

### See it work

Run all the hooks manually against every file (you don't have to actually commit
to test):

```bash
pre-commit run --all-files
```

You should see `gitleaks` and `bandit` **fail** — that's correct! They've found
the planted flaws. A failing Gate 1 looks something like:

```
gitleaks.................................................Failed
bandit..................................................Failed
```

Now try to actually commit — it will be blocked:

```bash
git add .
git commit -m "test"      # ← pre-commit runs, finds the secret, aborts the commit
```

That refusal is the entire point of Gate 1. The bad code never made it into a
commit.

> **Escape hatch (and a warning):** `git commit --no-verify` skips hooks. It
> exists for genuine emergencies, but if you're tempted to use it to get past a
> *real* finding, stop — that's the moment Gate 2 exists to catch. Never make a
> habit of `--no-verify`.

---

## 6. Gate 2 — security in CI (GitHub Actions)

**Goal of this gate:** run the *full* battery of checks on a server where nobody
can skip them, on every push and every pull request. This is the real
enforcement layer.

### What is GitHub Actions / CI?

**CI (Continuous Integration)** means: every time code is pushed, an automated
system checks it out onto a fresh machine and runs your tests/checks. **GitHub
Actions** is GitHub's built-in CI system. You describe what to run in a YAML file
under `.github/workflows/`, and GitHub runs it for you on every push/PR.

Our pipeline is [`.github/workflows/security.yml`](.github/workflows/security.yml).
Open it and follow along — here's how to read it.

### Anatomy of the workflow

```yaml
on:
  push:
    branches: [main]
  pull_request:
```

`on:` says **when** the workflow runs: on any push to `main`, and on every pull
request. PRs are the key one — that's where we want to catch problems *before*
they merge.

```yaml
permissions:
  contents: read
  security-events: write
```

`permissions:` follows the principle of **least privilege** — give the workflow
only the access it needs. It can read the code, and write security findings to
GitHub's Security tab. Nothing more.

Then come the **jobs** — each runs on its own fresh virtual machine, and by
default they run **in parallel** (faster):

```yaml
jobs:
  secrets:        # job 1 — gitleaks
  sast:           # job 2 — bandit
  dependencies:   # job 3 — pip-audit
  iac:            # job 4 — checkov
  image:          # job 5 — trivy (needs the iac job to pass first)
  deploy:         # the Gate-3 step (needs ALL of the above to pass)
```

Look at one job in detail — they all follow the same shape:

```yaml
sast:
  runs-on: ubuntu-latest          # start a clean Ubuntu machine
  steps:
    - uses: actions/checkout@v4   # step 1: download our repo onto it
    - uses: actions/setup-python@v5
      with: { python-version: "3.12" }   # step 2: install Python
    - run: pip install bandit     # step 3: install the scanner
    - run: bandit -r app          # step 4: RUN the scanner on our app/
```

That's it — a job is just "spin up a clean machine, install a tool, run the
tool." If the tool exits with an error (a finding), the job goes red, and a red
job can block the merge.

> **Why a fresh machine every time?** Reproducibility. The scan result depends
> only on your code, not on whatever happened to be installed on someone's
> laptop. This is also *why* you don't really need the tools installed locally —
> CI is the source of truth.

### The dependency chain (this is the clever part)

Look at the last two jobs:

```yaml
image:
  needs: [iac]                              # only build+scan the image if IaC passed
  ...

deploy:
  needs: [secrets, sast, dependencies, iac, image]   # only deploy if EVERYTHING passed
  if: github.ref == 'refs/heads/main'
  ...
```

`needs:` creates ordering and dependencies. The `deploy` job lists every scan
job in its `needs:`, which means **GitHub will not even start the deploy job
unless all five scans are green.** That's Gate 3 expressed in YAML — deployment
is physically gated behind passing security checks.

### See it run

Push this project to GitHub and the workflow runs automatically:

```bash
git add .
git commit -m "add security pipeline" --no-verify   # --no-verify only because the demo flaws would block Gate 1
git push origin main
```

Then on github.com open the **Actions** tab. You'll see the run, the parallel
jobs, and (because of the planted flaws) several red Xs. Click into any job to
read exactly what it found.

---

## 7. The exercise: turn the pipeline from RED to GREEN

This is the part where it clicks. Your mission: **fix all six planted flaws,
one at a time, and watch each scanner go green.**

Run everything locally first so you get fast feedback. There's a `Makefile` with
shortcuts:

```bash
make security      # runs all five scanners — expect lots of RED the first time
```

(or run them individually: `make secrets`, `make sast`, `make deps`, `make iac`,
`make image`.)

Now fix them in order. After each fix, re-run the relevant scanner and confirm
that finding disappears.

### Flaw #1 — the hardcoded secret (`app/main.py`)

```python
AWS_SECRET_ACCESS_KEY = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
```

**Why it's wrong:** anything written in code ends up in git history *forever*,
visible to everyone with repo access. Leaked cloud keys are one of the most
common causes of real breaches — bots scan public GitHub for them within minutes.

**The fix:** never put secrets in code. Read them from the environment at runtime:

```python
AWS_SECRET_ACCESS_KEY = os.environ["AWS_SECRET_ACCESS_KEY"]
```

The actual value then lives in a secrets manager (AWS Secrets Manager, GitHub
Actions secrets, etc.) and is injected as an env var at deploy time — never
committed. Re-run `make secrets` and `make sast`; the finding is gone.

### Flaw #2 — SQL injection (`app/main.py`)

```python
query = "SELECT * FROM users WHERE id = '%s'" % user_id
```

**Why it's wrong:** `user_id` comes from the user. If they pass
`1' OR '1'='1`, the query returns every row; worse inputs can delete tables.
Building SQL by gluing strings together is the classic #1 web vulnerability.

**The fix:** use **parameterised queries** — let the database driver safely
insert the value:

```python
cur.execute("SELECT * FROM users WHERE id = ?", (user_id,))
```

### Flaw #3 — `eval()` on user input (`app/main.py`)

```python
return jsonify(result=eval(expr))
```

**Why it's wrong:** `eval` runs whatever string it's given as Python code. A user
could send `__import__('os').system('rm -rf /')`. This is remote code execution —
about the worst bug there is.

**The fix:** never `eval` untrusted input. For evaluating a math expression
safely, use `ast.literal_eval` (which only allows literals) or a proper parser.
For the demo, just remove the endpoint.

### Flaw #4 — vulnerable dependency (`app/requirements.txt`)

```
Flask==2.0.0
```

**Why it's wrong:** old library versions accumulate publicly-known
vulnerabilities (CVEs). You inherit every bug in every library you import.

**The fix:** upgrade to a current, patched version:

```
Flask>=3.0
```

Re-run `make deps` (pip-audit) and the CVE finding clears.

> **Real-world habit:** SCA findings appear over time even if *you* change
> nothing, because new CVEs get disclosed. That's why tools like Dependabot or
> Renovate exist — they open PRs to bump vulnerable dependencies automatically.

### Flaw #5 — container runs as root (`Dockerfile`)

**Why it's wrong:** if an attacker breaks into a container running as `root` and
then escapes it, they're root on the host too. Running as an unprivileged user
contains the blast radius.

**The fix:** the Dockerfile already has the fix commented out — uncomment it:

```dockerfile
RUN adduser --disabled-password --gecos "" appuser
USER appuser
```

### Flaw #6 — insecure S3 bucket (`infra/s3.tf`)

**Why it's wrong:** an S3 bucket with no encryption stores your data in
plaintext, and no public-access block risks accidental exposure to the entire
internet (a top cause of real data leaks).

**The fix:** the Terraform file has the encryption and public-access-block
resources commented out — uncomment them, then re-run `make iac` (checkov).

### The payoff

Once all six are fixed:

```bash
make security      # everything GREEN
git add .
git commit -m "fix all security findings"   # Gate 1 now passes — no --no-verify needed!
git push
```

Open the Actions tab — the whole pipeline is green, and the `deploy` job (which
was blocked before) now runs. You've just experienced the full DevSecOps loop:
**a check caught a problem → you fixed it → the gate opened.**

---

## 8. Gate 3 — making the checks actually block deploys

Right now the checks *report* problems, but on GitHub a developer could still
click "merge" on a red PR if nobody's watching. To make the checks *binding*, use
**branch protection**.

On github.com:

1. Go to **Settings → Branches → Add branch protection rule**.
2. Branch name pattern: `main`.
3. Tick **Require status checks to pass before merging**.
4. In the search box, select the jobs from our workflow: `secrets`, `sast`,
   `dependencies`, `iac`, `image`.
5. (Recommended) also tick **Require a pull request before merging** so all
   changes go through review + checks, never straight to `main`.
6. Save.

**What you just did:** you told GitHub that `main` will reject any merge unless
those five security jobs are green. Now the gate isn't a suggestion — it's
enforced by the platform. This is the line between *"we have security scanning"*
and *"insecure code physically cannot ship."*

The Gate-3 `deploy` job in the workflow then becomes meaningful: it only runs
after a successful merge to `main`, and only because every scan passed. In a real
setup you'd replace its placeholder `echo` with your actual deploy steps (push
the image to ECR, update ECS/EKS, etc.) — deployment that is, by construction,
impossible without passing security.

---

## 9. Reading a scanner's output without panicking

The first time you run these tools, the wall of output is intimidating. Here's
how to read it like a pro.

**Every finding has a severity.** Usually `CRITICAL / HIGH / MEDIUM / LOW`.
Triage top-down: fix CRITICAL/HIGH first; MEDIUM/LOW can often wait or be
accepted. Our CI deliberately only *fails* the build on HIGH/CRITICAL image
findings (`severity: HIGH,CRITICAL` in the trivy step) so you're not blocked by
noise.

**Every finding has an ID and a link.** e.g. bandit's `B307`, a `CVE-2023-…`
number, or a checkov `CKV_AWS_…` code. Paste that ID into a search engine — it
leads to an explanation and the fix. You are never expected to know these by
heart.

**False positives happen.** Sometimes a tool flags something that's genuinely
fine in your context. Every tool has a way to suppress a specific finding *with a
documented reason* — e.g. a `# nosec` comment for bandit, or a `.checkov.yaml`
skip list. Use suppressions sparingly and **always leave a comment explaining
why**, so the next engineer knows it was a deliberate decision, not laziness.

> A trap I hit while building this very repo: bandit treats *any* comment
> containing the text `nosec` as "ignore this line." My placeholder comment
> happened to contain that word, which silently hid two real findings. Lesson:
> suppression mechanisms are powerful — know exactly how your tools' ones work.

**Green doesn't mean "perfectly secure."** It means "none of the patterns these
particular tools know about were found." Scanners are a safety net, not a
guarantee. They complement — never replace — secure design, code review, and
human judgement.

---

## 10. Where to go next

You've now got the core loop. Natural next steps, roughly in order:

- **Add SCA for your OS/system, not just Python:** trivy can scan filesystems and
  IaC too, not only images.
- **Automate dependency updates:** enable **Dependabot** (free on GitHub) so
  vulnerable libraries get an auto-PR.
- **Send findings to GitHub's Security tab:** most of these tools can output
  **SARIF**, a standard format GitHub understands, giving you a single dashboard
  of all findings across the repo.
- **DAST (Dynamic testing):** the five checks here are *static* (they read code
  at rest). DAST tools like OWASP ZAP attack the *running* app to find issues
  only visible at runtime. That's a Gate-4, post-deploy concept.
- **Cloud posture (CSPM):** tools like AWS Security Hub, AWS Inspector, or Prowler
  continuously scan your *live* AWS account for misconfigurations — the runtime
  cousin of the IaC scanning you did here.
- **Policy as code:** tools like OPA/Conftest let you write custom org rules
  ("no S3 bucket may ever be public") and enforce them in CI.

---

## 11. Glossary

| Term | Plain-English meaning |
|------|------------------------|
| **DevSecOps** | Building security checks into the normal dev/deploy pipeline so they run automatically. |
| **Shift left** | Catch problems as early in the lifecycle as possible (cheaper to fix). |
| **CI/CD** | Continuous Integration / Continuous Deployment — the automation that tests and ships your code on every change. |
| **Pipeline** | The series of automated steps a code change goes through (build, test, scan, deploy). |
| **Gate** | A checkpoint a change must pass before moving to the next stage. |
| **SAST** | Static Application Security Testing — scans *your* source code for insecure patterns. |
| **SCA** | Software Composition Analysis — scans your *dependencies* for known vulnerabilities. |
| **DAST** | Dynamic testing — attacks the *running* app to find runtime issues. |
| **IaC** | Infrastructure as Code — defining cloud resources in files (e.g. Terraform). |
| **CVE** | Common Vulnerabilities and Exposures — a public ID for a specific known vulnerability. |
| **SARIF** | A standard file format for sharing scanner results (e.g. into GitHub's Security tab). |
| **Least privilege** | Give every component only the minimum access it needs. |
| **Secret** | A credential — password, API key, token — that must never be public. |
| **False positive** | A finding the tool reports that isn't actually a problem in your context. |

---

*This is a teaching repo. The app in `app/` is intentionally insecure — study it,
fix it, but never ship it.*
