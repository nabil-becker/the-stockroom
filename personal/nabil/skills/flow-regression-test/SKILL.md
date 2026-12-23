---
name: flow-regression-test
description: "A bug or example gets a failing test before any fix, and every test is kept. Use when writing tests or fixing bugs."
metadata:
  version: "0.1.0"
  tier: primitive
---

# Regression test

- A bug gets a failing test before its fix, even if an earlier check missed it.
- A test must be able to fail, and must be seen to fail for the expected reason.
- Keep every test and run them all, so fixing one thing cannot quietly break another.
