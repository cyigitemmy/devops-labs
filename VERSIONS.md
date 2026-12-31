# Versions used in the book

| Software | Version in the laboratories | Used from |
|---|---|---|
| Ubuntu Server | 26.04 LTS (24.04 LTS also works) | Chapter 1 |
| Oracle VirtualBox | 7.2.x | Chapter 1 |
| Git | 2.53 (2.43 on Ubuntu 24.04) | Chapter 5 |
| Python | 3.14 (3.12 on Ubuntu 24.04) | Chapter 6 |
| pytest, requests, PyYAML | 9.2.0, 2.34.2, 6.0.5 | Chapter 6 |
| Java, Maven, Node.js | 25, 3.9.12, 22 (21, 3.8.7, 18 on Ubuntu 24.04) | Chapter 7 |
| Nexus Repository | 3.99.3-02 | Chapter 7 |
| Maven image | `maven:3.9-eclipse-temurin-21` | Chapter 8 |
| Java runtime image | `eclipse-temurin:21-jre-alpine` | Chapter 8 |
| Node.js image | `node:24-alpine` | Chapter 8 |
| Python image | `python:3.13-slim` | Chapter 8 |
| PostgreSQL image | `postgres:17-alpine` | Chapter 8 |
| Redis image | `redis:8-alpine` | Chapter 8 |
| Registry image | `registry:3` | Chapter 8 |
| Jenkins image | `jenkins/jenkins:2.580.3-lts-jdk21`; plugins in `lab09-1/platform/jenkins/plugins.txt` | Chapters 9 and 18 |
| AWS CLI | 2.44.10 | Chapters 10, 11, 14 and 16 |
| Training cloud (Moto) | `motoserver/moto:5.2.7` | Chapters 10, 11, 14 and 16 |
| kube-prometheus-stack (Helm chart) | 96.14.0, with Prometheus 3.13.7 (LTS), Alertmanager 0.35.1, Grafana 13.4.1 | Chapter 17 |
| Loki, Alloy | 3.7.11, 1.23.0 | Laboratory 17.2 |
| Redis exporter, Blackbox exporter, Mailpit | 1.101.1, 0.30.0, 1.35.1 | Chapter 17 |
| Gitleaks, Trivy, cosign | 8.30.1, 0.77.0, 3.1.7; the guards name them by digest | Chapter 18 |
| Argo CD (Helm chart `argo-cd`) | 3.6.7 (10.21.2) | Chapter 18 |
| Kyverno (Helm chart) | 1.20.0 (3.10.0) | Chapter 18 |
| k6 | `grafana/k6:2.4.0` | Chapter 19 |
| PgBouncer | `edoburu/pgbouncer:v1.26.2-p0` | Chapter 19 |
| restic, rest-server | 0.20.0, 0.15.0 | Chapter 19 |
| PostgreSQL driver of Fees Desk | 42.7.7 in `fees-desk` on purpose: it has known weaknesses, which you find and repair in Laboratory 18.1 (42.7.15) | Chapter 18 |
| boto3, Moto, pytest (Python packages) | 1.45.11, 5.2.7, 9.2.0 | Chapter 16 |
| nginx image | `nginx:1.30-alpine` | Chapter 11 |
| kind | 0.33.0 | Chapters 12 and 13 |
| Kubernetes and `kubectl` | 1.37.0 | Chapters 12 and 13 |
| Envoy Gateway | 1.10.1 | Chapter 12 |
| Helm | 4.3.3 | Chapter 13 |
| Metrics Server | 0.9.2 | Chapter 13 |
| Terraform | 1.17.3 | Chapter 14 |
| Ansible | 15.1.0 (14.7.0 on Ubuntu 24.04) | Chapter 15 |
| ansible-lint | 26.11.1 | Chapter 15 |
| Terraform providers | `kreuzwerker/docker` 4.7, `hashicorp/aws` 6.75 | Chapter 14 |
| Gitea image | `gitea/gitea:29.0.0-rootless` | Chapters 9 and 18 |
| SonarQube images | `sonarqube:26.12.0.136340-community`, `sonarsource/sonar-scanner-cli:12` | Chapter 9 |

Corrections and updates are recorded here, newest first:

- 29 December 2026: the book grew from 16 to 20 chapters, so folders were renamed:
  `lab03-2` is now `lab05-2`, and `lab05-1` and `lab05-2` are now `lab08-1` and
  `lab08-2`. Laboratories 2.1 to 5.1, 5.3, 6.1, 6.2, 7.1, 7.2, 9.1 to 9.3, 10.1, 10.2,
  11.1, 11.2, 12.1, 12.2, 13.1, 13.2, 14.1, 14.2, 15.1, 15.2,
  16.1, 16.2, 17.1, 17.2, 18.1, 18.2, 19.1, 19.2, 20.1 and 20.2 were added. Laboratories 10.1, 10.2, 11.1, 14.2 and 16.2 were
  tested in the training cloud, and not yet in a real AWS account.
- Kubernetes 1.38 appeared on 16 December 2026. Chapters 12 and 13 use 1.37, because kind 0.33.0
  brings this version. Nothing in the laboratories depends on the difference.
- 28 December 2026: the checker for Laboratory 8.2 no longer accepts a container
  that runs an older image. If its first check fails, run `docker compose up -d`.
- 28 December 2026: first draft.
