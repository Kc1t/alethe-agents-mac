# Windows to Mac port

Tracks the port of what the Mac app still lacks from the Windows app (`Kc1t/alethe-agents`, `main` at `c2cbf3d1` and
tag `v1.7.11`). One row per task; each PR marks its own row. States: `todo`, `in progress`, `done`, `skipped`
(the problem does not exist on the Mac), `draft` (stopped after two failures).

| ID | Title | State |
| --- | --- | --- |
| B1 | Merge what is open on the Mac | done |
| B2 | CI that builds and tests the Swift code | done |
| B3 | Screen captures in CI | done |
| B4 | Review the pending entries of the port ledger | todo |
| T1 | Pasting large text does not freeze the terminal | done |
| T2 | Closing a terminal ends everything it started | done |
| T3 | A hidden terminal keeps processing | draft |
| T4 | Discover sessions without scanning the disk every 2 s | done |
| T5 | Restore a terminal with long history without freezing the window | in progress |
| T6 | Open many terminals in a queue | in progress |
| T7 | Lighter startup and measuring | done |
| T8 | Hibernate only agents that are really idle | done |
| T9 | Do not reread whole conversations | done |
| T10 | Offer to bring agents back after a crash | done |
| T11 | Release hidden terminals after 5 minutes | todo |
| T12 | Less redrawing in the sidebar and the grid | in progress |
| O1 | Backup without data tied to the computer | done |
| O2 | 9router on this computer only | done |
| O3 | Safer conversation handoff | done |
| O4 | Review before installing an MCP from the catalog | done |
| O5 | Limits and logs | done |
| O6 | MCP: names and types | done |
| O7 | Codex: a failure is a failure | done |
| O8 | Worker in the right folder | done |
| O9 | `alethe_check` and `alethe_status` per planner | done |
| O10 | Per-turn time limit without losing work | done |
| O11 | Correct and light board | done |
| O12 | The agent knows it is in Alethe | done |
| O13 | Kimi, Grok and Codewhale; Codex models | done |
| O14 | Agent shells on the board | todo |
| O15 | Workers in live panes | todo |
| O16 | Phone opens agents and follows workers | todo |
| O17 | Kimi, OpenRouter and OpenCode Go usage | todo |
| O18 | Source control with nested repositories | todo |
| O19 | Playbooks | todo |
| O20 | Sync through Alethe Cloud | todo |
| I1 | Shortcuts in the right place | done |
| I2 | Say why the terminal did not open | done |
| I3 | Warn when saving fails | done |
| I4 | Ctrl+C twice does not end the session | done |
| I5 | Complete quick search | done |
| I6 | Theme follows the system | done |
| I7 | Leaner terminal header | done |
| I8 | Minimize a terminal | done |
| I9 | Home and notifications in the title bar | done |
| I10 | Top tabs | done |
| I11 | Lighter sidebar | done |
| I12 | Sidebar by keyboard and multiple selection | done |
| I13 | Quick shell and duplicate session | done |
| I14 | Appearance page with preview | done |
| I15 | Finishing touches | done |
| I16 | Simplified Chinese | in progress |
| C1 | An unknown pane does not break the project | done |
| C2 | Chat data | done |
| C3 | Read Claude events | done |
| C4 | Read Codex events | done |
| C5 | Conversation engine | done |
| C6 | Chat as a grid pane | done |
| C7 | The conversation on screen | done |
| C8 | Message field | done |
| C9 | Permissions, plans and questions | done |
| C10 | Message queue | done |
| C11 | Model, effort, commands and `!` | done |
| C12 | Terminal becomes chat and back (rewind, "Voltar até aqui", not ported) | done |
| C13 | Search, outline, images and links | done |
| C14 | Chat that orchestrates | done |
