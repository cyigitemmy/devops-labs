# DevOps Engineering: laboratory files

Laboratory files for *DevOps Engineering: A Self-Paced Path from Beginner to
Master* by Emmanuel Opeolorun Oloyede.

The book explains every step. This repository holds the starting files, the
checkers and the model solutions.

## Start here

Work on Ubuntu 24.04 or newer. Laboratory 1.1 in the book shows how to set it up.

```bash
git clone https://github.com/cyigitemmy/devops-labs.git
cd devops-labs
mkdir -p work && cd work
../lab01-1/check.sh <username>
```

Do your own work in the `work` folder. Git ignores it.

## What each folder holds

| Folder | Laboratory |
|---|---|
| `lab01-1` | 1.1 Preparing the lab machine |
| `lab01-2` | 1.2 Measuring a delivery process |
| `lab03-2` | 3.2 Resolving a merge conflict |
| `lab05-1` | 5.1 Fees Desk with Docker Compose |
| `lab05-2` | 5.2 Smaller, safer images in your own registry |
| `fees-desk` | Source code of the sample application |

| File | Purpose |
|---|---|
| `start.sh` | Creates your starting files |
| `check.sh` | Checks your finished work and gives a score out of 10 |
| `test_*.sh` | The author's tests of the laboratory; learners do not need them |
| `solution/` | A model answer. Try the laboratory first |

## If you are stuck

1. Read the *If a check fails* table in the laboratory.
2. Search the **Discussions** tab of this repository.
3. If nobody has asked, start a discussion. Give the laboratory number, the
   command you typed and the full message you received. Remove passwords first.

If you think the book is wrong, open an **Issue** instead.

## Licence

The files in this repository are free to use, change and share under the
[MIT licence](LICENSE). The text and figures of the book are **not** covered by
it: © 2026 Emmanuel Opeolorun Oloyede, all rights reserved.

Fees Desk is a teaching example. It has no login and no audit trail, so do not
use it to record real payments.
