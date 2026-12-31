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
| `lab02-1` | 2.1 Reading a server's files and logs |
| `lab02-2` | 2.2 Users, permissions and services |
| `lab03-1` | 3.1 A subnet plan |
| `lab03-2` | 3.2 Six broken connections |
| `lab04-1` | 4.1 A health monitor |
| `lab04-2` | 4.2 A safe deployment script over SSH |
| `lab05-1` | 5.1 Branches, pull requests and a protected main |
| `lab05-2` | 5.2 Resolving a merge conflict |
| `lab05-3` | 5.3 Six Git rescues |
| `lab06-1` | 6.1 A log analyser with tests |
| `lab06-2` | 6.2 A tool that talks to a web service |
| `lab07-1` | 7.1 Building and testing two applications |
| `lab07-2` | 7.2 Publishing to an artifact repository |
| `lab08-1` | 8.1 Fees Desk with Docker Compose |
| `lab08-2` | 8.2 Smaller, safer images in your own registry |
| `lab09-1` | 9.1 A first pipeline as code |
| `lab09-2` | 9.2 Pull requests, a gate and one version per change |
| `lab09-3` | 9.3 A quality gate with SonarQube |
| `lab10-1` | 10.1 Accounts and least privilege (AWS, or a training cloud without an account) |
| `lab10-2` | 10.2 A private network and a server (AWS, or the training cloud) |
| `lab11-1` | 11.1 A service that survives the loss of a server (AWS, or the training cloud) |
| `lab11-2` | 11.2 Continuous deployment with a canary and rollback (Jenkins) |
| `lab12-1` | 12.1 Fees Desk on a Kubernetes cluster of three nodes |
| `lab12-2` | 12.2 Storage, backup and one front door (Gateway API) |
| `lab13-1` | 13.1 One Helm chart for many programs, access rights and closed networks |
| `lab13-2` | 13.2 Autoscaling, and a node that is emptied for a repair |
| `lab14-1` | 14.1 Terraform: one module, two schools |
| `lab14-2` | 14.2 Terraform: a network, servers and a shared state (AWS, or the training cloud) |
| `lab15-1` | 15.1 Ansible: two servers from one description |
| `lab15-2` | 15.2 Ansible: roles, an encrypted secret, and releases by Jenkins |
| `lab16-1` | 16.1 Python: a tool that finds idle resources (training cloud) |
| `lab16-2` | 16.2 Python: backup and restore of disks with boto3 (AWS, or the training cloud) |
| `lab17-1` | 17.1 Prometheus and Grafana: a cluster under observation |
| `lab17-2` | 17.2 Alerts, mails and logs: an application that says when it needs help |
| `lab18-1` | 18.1 A pipeline that refuses: secrets, weak libraries, signed images |
| `lab18-2` | 18.2 GitOps with Argo CD: a cluster that looks after itself |
| `lab19-1` | 19.1 How many families? A target, a load test, and the hidden limit |
| `lab19-2` | 19.2 The fire: a backup that tells the truth, and a drill with a clock |
| `lab20-1` | 20.1 One command, one service: a golden path for other teams |
| `lab20-2` | 20.2 The master project: a platform built by one command, and six surprises |
| `fees-desk` | Source code of the sample application |

| File | Purpose |
|---|---|
| `start.sh` | Creates your starting files |
| `check.sh` | Checks your finished work and gives a score out of 10 |
| `test_*.sh` | The author's tests of the laboratory; learners do not need them |
| `author/` | Shared parts of the author's tests |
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
