# Changelog

## [1.0.1] - 2026-12-17

- Declare the skill's tier and the skills it uses (#208).

## [1.0.0] - 2026-12-14

- New skill: tells an agent to write a spigot entry (asked, out, evidence, friction, resources; text and ids only) at the end of each unit of work as a file in the drop folder, asks the user once which store to use (git folder, web endpoint or bucket) and records the choice in .spigot/store.json, with a reference architecture for each sink. Needs the spigot Feature and register-engine's ingest drop to store the entries.

