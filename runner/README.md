<!-- بسم الله الرحمن الرحيم -->
# sp_triage® runner 2026.12.19.5

One PowerShell file that runs the SQLDBA.ORG diagnostic scripts against a list of SQL Server instances and saves the results as CSV files on your computer. Scripts from SQLTriage 14161a0b (2026-12-19).

## How to run it

1. Download `sp_triage®.ps1` from this release (or the release zip) and check its SHA-256 against `sp_triage®.ps1.sha256`.
2. Right-click the file, **Run with PowerShell**. Or, in Windows PowerShell 5.1: `.\sp_triage®.ps1`
3. Type or paste the instance names (one per line), choose Windows authentication, a SQL login or **Entra ID (MFA, sign in with a code)**. Press **Check servers**. The list shows, for every server, what will be created and what is left in place.
4. Press **Run**. **Run** stays greyed out until **Check servers** has passed, and again after any change to the server list, the login, the scripts or an option. It checks again and asks before it changes anything.
5. Results go to `Documents\SQLDBA-Runner\<date_time>\` with a zip next to it.

Without a window: `.\sp_triage®.ps1 -NoGui -ServerList 'SQL01,SQL02\INST1'`. Add `-PlanOnly` to see what would happen and change nothing. `Get-Help .\sp_triage®.ps1 -Full` lists every option.

Every SQL Server on this computer (for example, run by hand on each VM): `.\sp_triage®.ps1 -NoGui -AllLocalInstances`. It reads the installed instances from the registry, skips (and logs) any whose service is not running, waits only 5 seconds for each login, logs one line for an instance it cannot log in to and moves on to the next. The log ends with how many instances were reached, skipped and could not connect. In the window, **Find local instances** fills the server box with the same list.

The file is signed by SQLDBA.ORG (Authenticode, Certum). `Get-AuthenticodeSignature .\sp_triage®.ps1` should say `Valid`. If you change one character, the signature breaks.

## What it runs

| Script | Creates on the server | CSV name | SHA-256 of the .sql file |
|---|---|---|---|
| sp_ineachdb (needed by sp_Blitz) | procedure `master.dbo.sp_ineachdb` | sp_ineachdb | `8a367a40a95f5d2f66927a384bad2543c8ef6337ae1eb68ea7e6b292e73480f5` |
| sp_Blitz (Brent Ozar's health check) | procedure `master.dbo.sp_Blitz`; table `master.dbo.sqldba_sp_Blitz_output` | sp_Blitz | `53c9d5e2468f6da3a0231672c50a050c302f224a6ad68a615e3e5ef3599d582e` |
| sp_PerfCheck (Darling Data performance check) | procedure `master.dbo.sp_PerfCheck` | sp_PerfCheck | `68a89e4fee6805c446670b7a090f54a44cdd7ffde47ea5fdf77f83f892f6119a` |
| Security checklist (stpSecurity_Checklist) | procedure `master.dbo.stpSecurity_Checklist`; table `master.dbo.stpSecurity_Checklist_Table` | stpChecklist_Seguranca | `84b9ea28967004fcd30c3525b7f4cf33f2133ba598687f40ba9bf641a428a2ec` |
| sp_triage (SQLDBA.ORG health and performance triage) | procedure `master.dbo.sp_triage®`; table `master.dbo.sqldba_sp_triage®_output` (sp_triage deletes its own rows older than 180 days from it) | SQLDBA.ORG.sp_triage | `1c94664ccd7619209bb18ef3e9f985c5e2a7c281d9cdd4b5f78916373bece019` |
| DBA quick view (off by default: turns xp_cmdshell on while it runs) *(optional)* | procedure `msdb.dbo.SP_DBA_QUICKVIEW`; schema `master.dba`; table `master.dba.sqldba_quickview` (the quick view deletes its own rows older than 60 days); view `msdb.dbo.viewof_dba_quickview` | dba_quickview | `800bfbda30114271b21f8a434179c42f60c940cc0c300698a1be0ad52e93288c` |
| As-built facts (read-only: configuration, storage, backups, HA, security) | nothing | asbuilt_facts | `47dd03f13533282670c29ad7b50d9f5aa02267e78ec5db0a307cb544fee0edca` |

The procedures are created in `master` (the quick view in `msdb`) unless you choose another place (below). The results tables are the ones the SQLTriage app uses.

## Where the procedures go (target database and schema)

- **Database** and **Schema** (`-TargetDatabase`, `-TargetSchema`) choose where the procedures and their results tables are created. The default is `master` and `dbo`, as before.
- The database must already exist, be online and be writable. The runner never creates a database, a login, a user or a permission. A missing schema is created (`CREATE SCHEMA`), and removed again by **Remove procedures after the run** if this run created it.
- The procedures find each other in the chosen place: sp_Blitz calls its own copy of sp_ineachdb, and sp_triage reads sp_Blitz's and the security checklist's results from the chosen database and schema.
- A database name is at most 18 characters and a schema name at most 10 (letters, digits and `_`), because the scripts' own export parameters are that long. `tempdb`, `model`, `sys`, `INFORMATION_SCHEMA` and `guest` are refused.
- The DBA quick view always uses `msdb` and `master.dba`. With another target, or with **Pack**, choose it off; the runner refuses it otherwise.

## Pack (leave the server's own copies alone)

**Pack** (`-Pack`) is for a server whose own copy of a script must not change, for example an older sp_Blitz that a job of theirs calls.

- Every procedure and results table is created under a new name that carries a tag for this run (`sp_Blitz_sqldba_1a2b3c4d`, ...), in the chosen database and schema.
- The scripts run, the CSVs and reports are written, and then everything the pack created is removed. Procedures already on the server are never replaced or removed.
- `run.log` and `manifest.json` record the tag.

## Procedures already on the server (version check)

**Check servers** reads the version of every bundled procedure that is already there (sp_Blitz and sp_ineachdb: `@Version` and `@VersionDate`; sp_PerfCheck: `@version` and `@version_date`) and compares it with the bundled copy:

- **Same**: left as it is.
- **Newer** on the server: left as it is; the plan says so.
- **Older**, or the same version with different text: the plan says "older than the bundled copy". If none of the update options is ticked, the window asks: **Yes** updates the older ones (`-UpdateOutdated`), **No** runs a Pack instead (the server's copies stay), **Cancel** runs the server's own copies.
- **Update existing procedures** (`-UpdateExisting`) still replaces every procedure that differs, newer or not.
- **sp_triage with an older version number**: updating stays your choice. When you press **Run**, a second window recommends the update, says what changed, and offers **Update** (replace the procedure, then run; its results tables are kept) or **Keep the old one**. A run with `-NoGui` asks nothing: run.log and the console carry a RECOMMENDED line, and `-UpdateOutdated` does the update.

## Use the latest results already on the server

**Use latest values if they exist** (`-UseLatest`) skips a script whose results table already holds rows, and reads those rows instead of running the script again. **Check servers** shows the date of the newest row and the row count of each results table.

Use it to make one report for a whole estate when some servers ran earlier: run once over every server, and the servers that already ran are read, not run again. sp_triage always runs again when **Anonymise names** is ticked, because its stored rows are not anonymised. It cannot be combined with **Pack**, which starts with empty tables.


## Entra ID sign-in (MFA)

For a server that takes Microsoft Entra ID logins with MFA, choose **Entra ID (MFA, sign in with a code)** (`-EntraMfa`).

- The runner shows a web address and a code. Open the address in any browser, on any device, enter the code and sign in there with your MFA.
- The sign-in talks only to Microsoft's sign-in service (`login.microsoftonline.com`). No data leaves your computer: the runner only receives a sign-in token for SQL Server (scope `https://database.windows.net/.default`).
- The token stays in the runner's memory. It is never written to `run.log` or any file. One sign-in serves every server of the run; **Check servers** and **Run** each sign in once.
- It signs in as the public client application `2fd908ad-0664-4344-b9be-cd3e8b574c38`, the one Microsoft's own SQL client driver (Microsoft.Data.SqlClient) uses for Entra sign-in. `-EntraClientId` uses another one.
- Your organisation's Conditional Access rules can block this sign-in (for example, a rule that blocks the device code flow, or allows only managed devices). If they do, run the `.sql` files in SSMS with your usual Entra sign-in: `RUN-IN-SSMS.txt` has the steps.
- On a computer joined to Entra ID, the runner first tries **Active Directory Integrated** (your Windows sign-in, no code). If that cannot sign in, it shows the code.
- A guest account signing in to another organisation's servers: add `-EntraTenant <their domain>`.

## Azure SQL Managed Instance (untested on MI)

- The runner reads each instance's engine edition. On a Managed Instance (engine edition 8) it does not run the security checklist (`stpChecklist_Seguranca`) or the DBA quick view: they read the registry, services and proxies, or switch `xp_cmdshell`, which a Managed Instance does not have. The plan, `run.log` and the health summary say "not applicable"; nothing of theirs is installed.
- On any server: when one check inside a script fails, the runner keeps and saves the result sets that script already returned, records the error, and counts the script as failed.
- `run.log` names the login, its server roles, and whether it has VIEW SERVER STATE and VIEW ANY DEFINITION, so a permission refusal can be told apart from a platform refusal.
- None of this has run on a real Managed Instance yet: untested on MI.

## What it creates, and what it leaves

- A procedure is created **only when it is missing**. An existing procedure is left as it is, unless you tick **Update existing procedures** (`-UpdateExisting`) or **Update older procedures** (`-UpdateOutdated`).
- Nothing is removed after the run, unless you tick **Remove procedures after the run** (`-RemoveAfter`). That removes only the procedures and tables **this run** created.
- Before anything runs, the window and `run.log` list every object and what will happen to it.
- Server settings (`sys.configurations`) are recorded before the run. Any setting a script changed is put back at the end, and the log names it.
- The scripts need a login that can create procedures in the target database (`master` by default) and read server state; sysadmin gives the full result.

## Upload to SQLDBA.ORG (only when you tick it)

For a computer where results cannot be copied off by hand. Off by default.

- SQLDBA.ORG sends you an **upload file**: one line, the upload address with its token. Tick **Upload results to SQLDBA.ORG** and choose that file, or run with `-Upload -UploadTokenFile <file>`. **Check servers** reads the file first, so a bad or missing file stops before anything runs.
- After the run, the sp_triage, sp_Blitz and quickview CSVs are sent with Microsoft's AzCopy, one file at a time. Nothing else is sent: not the zip, the report, `run.log` or the other CSVs.
- With **Anonymise names** on, only the anonymised sp_triage results are sent, and the server is named Instance 1, 2, ... in the file name and in its ServerName column. The copies that are sent are in the run's `upload` folder.
- `run.log` and `manifest.json` list every file sent and the answer to each. The token itself is never written to any file.
- A file that could not be sent is an error on screen and in `run.log`, and the run ends with exit code 7. Nothing is retried and nothing already there is overwritten.
- AzCopy: the runner uses `azcopy.exe` from its own folder. When it is not there, the runner downloads AzCopy v10 from Microsoft (`https://aka.ms/downloadazcopy-v10-windows`) into that folder. It runs `azcopy.exe` only when its Authenticode signature is Valid and from Microsoft Corporation; otherwise it refuses, says why, and runs nothing (exit code 7). **Check servers** says whether `azcopy.exe` is there.

## What it never does

- It uploads nothing unless you tick **Upload results to SQLDBA.ORG** (`-Upload`). Without it, the only network connections it makes are the SQL Server connections you ask for, and, only with the Entra ID sign-in, Microsoft's sign-in service for the sign-in itself.
- It never creates logins, users or permissions. It runs with the login you give it and nothing more.
- It installs nothing on your computer: no modules, no services. It uses the SQL client built into Windows. (With Upload only, it may download Microsoft's `azcopy.exe` next to itself; see above.)

## What you get

- One CSV per result set, in the SQLTriage app's own format and file names (`<server>_<name>_<yyyyMMdd_HHmmss>.csv`), so SQLTriage can read them later. Other result sets go to `more\`, and messages the scripts print go to `messages\`.
- `report.html` and `report.md`: every result in one page, one section per instance and per result set, ready to paste into a wiki page (Confluence or similar). The HTML is one file with no links out. Every value is escaped and shown in full, except query plan XML (sp_Blitz's QueryPlan and QueryPlanFiltered, sp_triage's QueryPlan): the page shows a short Plan summary instead (estimated cost, missing indexes, the plan's warnings), and the CSVs keep the full plans.
- `documentation\`: a short pack per instance, in HTML and Markdown (the Markdown pastes into Confluence; headings start at level 2 and nothing relies on links).
  - `NN-<server>-summary`: the health summary. A verdict, a status for each of six areas (Security, Performance, Reliability, Compliance, Cost, Blocking), at most seven findings and a Not checked list. The status is the worst severity sp_triage itself gave in that area; the runner adds no score of its own.
  - `NN-<server>-asbuilt`: the as-built record. Identity, OS and services, every server setting, storage, tempdb, databases, backup history, availability groups, and server and database security, read by the bundled `asbuilt-facts.sql` (read-only: it writes only temporary tables). Anything this login cannot read prints "Not collected" with the reason. SQL Server hides rows a login may not see without an error, so lists of logins, permissions, databases and files need VIEW ANY DEFINITION (sysadmin has it); without it they print "Not collected" rather than a partial list. Backup dates count only this server's own backups since the database was created or last restored. Host facts SQL Server cannot see (CPU model, page file, disk block size, patches, firewall) print "Not collected" for filling in by hand. sp_triage's own verdicts and sp_Blitz's Server Info rows follow.
  - `index`: one row per instance.
  - Every page carries a "Commercial in confidence" line at the top and bottom, and on every printed page.
- `run.log`: every step, with the plan and the settings check.
- `manifest.json`: the runner's version and SHA-256, the SHA-256 of every script, what was created or removed on each server, and the SHA-256 of every CSV.
- A zip of the folder.

## Sharing the report (Anonymise names)

Tick **Anonymise names** (`-Anonymise`) before a run whose report others will read. sp_triage then runs with `@Anonymise = 1`: its rows show server, database, login, file and IP names as tokens (SERVER_01, DB_01, ...), and it writes nothing to its table. Every file the run writes names each server Instance 1, 2, ...: the CSV file names and their ServerName column, `run.log`, `manifest.json`, the report and `documentation\`. The runner hides the server name as you typed it (an IP address too), its host part, and the name the server reports (`@@SERVERNAME`) and its machine part.

The key that maps each label back to the real name is `<run folder>.names-key.csv`, written BESIDE the run folder. It is not in the folder or its zip. Keep it, and do not send it.

What is still in the files: outside sp_triage, only server names are replaced. The other scripts' results (sp_Blitz and the rest) keep database, login, table and procedure names, and so does any text a script wrote. The procedures and tables the runner creates keep their names. Read the files before you share them.

With Anonymise names on, the health summaries in `documentation\` show only areas, check names, severities, counts and hours, and name the instance Instance N. The as-built files keep the instance's settings, database and file names; only the server name is replaced.

## Locked-down computers (Constrained Language Mode)

If PowerShell runs in Constrained Language Mode, the runner says so and stops. Run the `.sql` files in the `sql` folder in SQL Server Management Studio instead: `RUN-IN-SSMS.txt` has the steps and every command.

## Licences

`LICENCE.txt`, next to the runner, says which licence covers which part.

The runner's code is GPL-3.0 (this repository). sp_Blitz and sp_ineachdb are MIT (Brent Ozar Unlimited); sp_PerfCheck is MIT (Darling Data). Each script keeps its own header.


