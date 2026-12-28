# Versions used in the book

| Software | Version in the laboratories | Used from |
|---|---|---|
| Ubuntu Server | 26.04 LTS (24.04 LTS also works) | Chapter 1 |
| Oracle VirtualBox | 7.2.x | Chapter 1 |
| Maven image | `maven:3.9-eclipse-temurin-21` | Chapter 5 |
| Java runtime image | `eclipse-temurin:21-jre-alpine` | Chapter 5 |
| Node.js image | `node:24-alpine` | Chapter 5 |
| Python image | `python:3.13-slim` | Chapter 5 |
| PostgreSQL image | `postgres:17-alpine` | Chapter 5 |
| Redis image | `redis:8-alpine` | Chapter 5 |
| Registry image | `registry:3` | Chapter 5 |

Corrections and updates are recorded here, newest first:

- 28 December 2026: the checker for Laboratory 5.2 no longer accepts a container
  that runs an older image. If its first check fails, run `docker compose up -d`.
- 28 December 2026: first draft.
