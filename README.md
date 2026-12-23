# sqldba
SQL DBA Consulting tools

## Scripts

All SQL scripts are in [`scripts`](scripts). Read a script before you run it, and try it on a test server first.

| Script | What it does | Changes anything? |
|---|---|---|
| `SQLDBA.ORG.sp_triage.sql` | Health check of a whole instance | Creates a procedure and saves its results in a table |
| `perf.sql` | Quick look at performance | No |
| `09. Do Stats.sql` | Lists stale statistics and heaps with forwarded records | No, unless you set `@UpdateStats = 1` |
| `index-consolidation.sql` | Finds unused, duplicate and mergeable indexes, and prints the change and its rollback | No |
| `nvarchar-max-audit.sql` | Finds `nvarchar(max)` columns that could be smaller, and prints a fix script | No |
| `db-resource-share.sql` | Shows each database's share of CPU, IO and memory | No |
| `fix-vlfs.sql` | Shrinks and regrows transaction logs that have too many VLFs | No, unless you set `@WhatIf = 0` |
| `SQLDBA.ORG Alert Pack.sql` | Installs, removes or reports SQL Agent alerts | Yes, by the action you choose at the top |
| `dba-quick-view.sql` | Daily summary of jobs, backups and errors | Creates a procedure, a table and a view |
| `asbuilt-facts.sql` | Lists how a server is set up | No |
| `mi-probe.sql` | Checks what a login can read on a Managed Instance | No |
| `stpChecklist_Seguranca.sql` | Security checklist, based on Dirceu Resende's (MIT) | Creates a procedure and saves its results in a table |
| `sp_Blitz.sql`, `sp_ineachdb.sql` | From the First Responder Kit by Brent Ozar Unlimited (MIT) | Creates a procedure |
| `sp_PerfCheck.sql` | By Erik Darling (MIT) | Creates a procedure |

`sp_triage®.ps1` runs them together. See [`runner/README.md`](runner/README.md).
