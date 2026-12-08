# sp_triage® runner 2026.12.08

One PowerShell file that runs the SQLDBA.ORG diagnostic scripts against a list of SQL Server instances and saves the results as CSV files on your computer. Scripts from SQLTriage 553c2706 (2026-12-08).

## How to run it

1. Download `sp_triage®.ps1` from this release (or the release zip) and check its SHA-256 against `sp_triage®.ps1.sha256`.
2. Right-click the file, **Run with PowerShell**. Or, in Windows PowerShell 5.1: `.\sp_triage®.ps1`
3. Type or paste the instance names (one per line), choose Windows authentication or a SQL login, and press **Check servers**. The list shows, for every server, what will be created and what is left in place.
4. Press **Run**. It checks again and asks before it changes anything.
5. Results go to `Documents\SQLDBA-Runner\<date_time>\` with a zip next to it.

Without a window: `.\sp_triage®.ps1 -NoGui -ServerList 'SQL01,SQL02\INST1'`. Add `-PlanOnly` to see what would happen and change nothing. `Get-Help .\sp_triage®.ps1 -Full` lists every option.

The file is signed by SQLDBA.ORG (Authenticode, Certum). `Get-AuthenticodeSignature .\sp_triage®.ps1` should say `Valid`. If you change one character, the signature breaks.

## What it runs

| Script | Creates on the server | CSV name | SHA-256 of the .sql file |
|---|---|---|---|
| sp_ineachdb (needed by sp_Blitz) | procedure `master.dbo.sp_ineachdb` | sp_ineachdb | `8a367a40a95f5d2f66927a384bad2543c8ef6337ae1eb68ea7e6b292e73480f5` |
| sp_Blitz (Brent Ozar's health check) | procedure `master.dbo.sp_Blitz`; table `master.dbo.sqldba_sp_Blitz_output` | sp_Blitz | `53c9d5e2468f6da3a0231672c50a050c302f224a6ad68a615e3e5ef3599d582e` |
| sp_PerfCheck (Darling Data performance check) | procedure `master.dbo.sp_PerfCheck` | sp_PerfCheck | `68a89e4fee6805c446670b7a090f54a44cdd7ffde47ea5fdf77f83f892f6119a` |
| Security checklist (stpSecurity_Checklist) | procedure `master.dbo.stpSecurity_Checklist`; table `master.dbo.stpSecurity_Checklist_Table` | stpChecklist_Seguranca | `7a00d06f439f4519798e70ecb9538a525d1ad4484eaceb023f0d78ff8b09530f` |
| sp_triage (SQLDBA.ORG health and performance triage) | procedure `master.dbo.sp_triage®`; table `master.dbo.sqldba_sp_triage®_output` (sp_triage deletes its own rows older than 180 days from it) | SQLDBA.ORG.sp_triage | `022aee0643daf76d9418022a75a2e2b7f86e9eca5cdb9f65f94309dcad53f831` |
| DBA quick view (off by default: turns xp_cmdshell on while it runs) *(optional)* | procedure `msdb.dbo.SP_DBA_QUICKVIEW`; schema `master.dba`; table `master.dba.sqldba_quickview` (the quick view deletes its own rows older than 60 days); view `msdb.dbo.viewof_dba_quickview` | dba_quickview | `78fe57e7c1e6eaf2525bafc3fed30231bd87a7245dd132d428092cc5c17b8c09` |

The procedures are created in `master` (the quick view in `msdb`). The results tables are the ones the SQLTriage app uses.

## What it creates, and what it leaves

- A procedure is created **only when it is missing**. An existing procedure is left as it is, unless you tick **Update existing procedures** (`-UpdateExisting`).
- Nothing is removed after the run, unless you tick **Remove procedures after the run** (`-RemoveAfter`). That removes only the procedures and tables **this run** created.
- Before anything runs, the window and `run.log` list every object and what will happen to it.
- Server settings (`sys.configurations`) are recorded before the run. Any setting a script changed is put back at the end, and the log names it.
- The scripts need a login that can create procedures in `master` and read server state; sysadmin gives the full result.

## What it never does

- It never uploads anything. The only network connections it makes are the SQL Server connections you ask for.
- It never creates logins, users or permissions. It runs with the login you give it and nothing more.
- It installs nothing on your computer: no modules, no services. It uses the SQL client built into Windows.

## What you get

- One CSV per result set, in the SQLTriage app's own format and file names (`<server>_<name>_<yyyyMMdd_HHmmss>.csv`), so SQLTriage can read them later. Other result sets go to `more\`, and messages the scripts print go to `messages\`.
- `report.html` and `report.md`: every result in one page, one section per instance and per result set, ready to paste into a wiki page (Confluence or similar). The HTML is one file with no links out. Every value is escaped and shown in full.
- `run.log`: every step, with the plan and the settings check.
- `manifest.json`: the runner's version and SHA-256, the SHA-256 of every script, what was created or removed on each server, and the SHA-256 of every CSV.
- A zip of the folder.

## Sharing the report (Anonymise names)

Tick **Anonymise names** (`-Anonymise`) before a run whose report others will read. sp_triage then runs with `@Anonymise = 1`: its rows show server, database, login, file and IP names as tokens (SERVER_01, DB_01, ...), and it writes nothing to its table. The report names the instances Instance 1, 2, ... The other scripts' results can still contain real names, and the CSVs and `run.log` keep them: read the page before you share it.

## Locked-down computers (Constrained Language Mode)

If PowerShell runs in Constrained Language Mode, the runner says so and stops. Run the `.sql` files in the `sql` folder in SQL Server Management Studio instead: `RUN-IN-SSMS.txt` has the steps and every command.

## Licences

The runner is GPL-3.0 (this repository). sp_Blitz and sp_ineachdb are MIT (Brent Ozar Unlimited); sp_PerfCheck is MIT (Darling Data). Each script keeps its own header.
