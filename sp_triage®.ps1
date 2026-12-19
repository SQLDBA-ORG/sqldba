# بسم الله الرحمن الرحيم
<#
.SYNOPSIS
    sp_triage(R) runner from SQLDBA.ORG: runs the SQLDBA.ORG diagnostic scripts against a list of
    SQL Server instances and saves the results as CSV files on this computer.

.DESCRIPTION
    Type or paste SQL Server instance names (one per line), pick Windows, SQL login or Entra ID, and press Run.
    The runner connects to each instance in turn with System.Data.SqlClient (built into Windows),
    runs the scripts bundled inside this file, and saves every result set as a CSV file.

    WHAT IT CREATES ON EACH SERVER (listed on screen and in run.log before anything runs)
      - The diagnostic procedures it needs, ONLY when they are missing (see the "What will happen" list).
        An existing procedure is left as it is, unless you tick "Update existing procedures".
      - The results tables the procedures write to (master.dbo.sqldba_sp_Blitz_output and others),
        exactly as the SQLTriage app does, when they are missing.
      - All of these go in master.dbo unless you choose another database and schema (-TargetDatabase, -TargetSchema).
      - "Pack" (-Pack) creates them under names tagged for the run and removes them after; "Read-only" (-ReadOnly)
        creates nothing at all and runs the SQLTriage corpus checks as plain queries.
      - Nothing is removed after the run, unless you tick "Remove procedures after the run". That removes
        only the procedures and tables THIS run created.
      - Server settings (sys.configurations) are recorded before the run. Any setting a script changed
        is put back at the end, and the log says which.

    WHAT IT NEVER DOES
      - It uploads nothing unless you tick "Upload results to SQLDBA.ORG" (-Upload; see UPLOAD below). Without it,
        it makes no network calls other than the SQL connections you ask for (and, only with the Entra ID sign-in,
        Microsoft's sign-in service for the sign-in itself).
      - It never creates logins, users or permissions. It runs with the login you give it and nothing more.
      - It never installs modules or other software on this computer. (With Upload only: when azcopy.exe is not next to
        the runner, it downloads Microsoft's azcopy.exe there; see UPLOAD.)

    WHERE THE RESULTS GO
      Documents\SQLDBA-Runner\<date_time>\ : one CSV per result set, report.html and report.md (every
      result in one page, for a wiki), run.log, manifest.json (SHA-256 of every script and file), and a zip
      of the folder next to it. The CSVs at the top of the folder use the
      SQLTriage app's own file names and format, so they can be read by SQLTriage later.

    UPLOAD (off unless you tick it)
      For a computer where results cannot be copied off by hand. SQLDBA.ORG sends you an upload file: one line, the
      upload address with its token. Tick "Upload results to SQLDBA.ORG" and choose that file (or pass -Upload
      -UploadTokenFile <file>). After the run, the sp_triage, sp_Blitz and quickview CSVs are sent with Microsoft's AzCopy,
      one file at a time, to that address; with "Anonymise names" on, only the anonymised sp_triage results are sent, with the
      server named Instance 1, 2, ... (copies in the upload folder of the run). Nothing else is sent: not the zip,
      the report, run.log or the other CSVs. run.log and manifest.json list every file sent and the answer to each;
      the token itself is never written anywhere. A file that could not be sent is an error, and the run ends with
      exit code 7.
      AzCopy: the runner uses azcopy.exe from its own folder. When it is not there, the runner downloads AzCopy v10 from
      Microsoft (https://aka.ms/downloadazcopy-v10-windows) into that folder before the run. It runs azcopy.exe only when
      its Authenticode signature is Valid and from Microsoft Corporation; otherwise it refuses, says why, and runs nothing.

    LOCKED-DOWN COMPUTERS
      If PowerShell runs in Constrained Language Mode, the runner shows the steps to run the .sql files
      (shipped beside it in the release zip) in SQL Server Management Studio instead.

.PARAMETER ServerList
    Instance names. Each value may hold several names separated by commas, semicolons or new lines.
    With -NoGui the run starts at once; without it, the names fill the box in the window.

.PARAMETER ServerListFile
    A text file with one instance name per line (blank lines and lines starting with # are skipped).

.PARAMETER AllLocalInstances
    Find every SQL Server instance installed on THIS computer and run against each one. The list comes from the
    registry (HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL, 64-bit and 32-bit views). The default
    instance (MSSQLSERVER) is reached as the computer name, a named instance as COMPUTER\NAME. An instance whose
    service is not running is skipped and logged; that is not a failure. Adds to -ServerList and -ServerListFile when
    they are given (duplicates are dropped). The connect timeout drops to 5 seconds unless -ConnectTimeout is given,
    so an instance you cannot log in to fails quickly, gets one log line, and the run moves on to the next one.
    If no instance is found, the runner says so and exits with code 0.

.PARAMETER NoGui
    Run in this console without a window (needs -ServerList, -ServerListFile or -AllLocalInstances).

.PARAMETER SqlLogin
    Use this SQL login instead of Windows authentication. With -NoGui the password is asked for
    (or read from standard input with -PasswordFromStdin).

.PARAMETER SqlCredential
    A PSCredential for a SQL login (for example from Get-Credential), instead of -SqlLogin.

.PARAMETER EntraMfa
    Sign in with Microsoft Entra ID and MFA, using a code: the runner shows a web address and a code, you enter the
    code in any browser and sign in there. The sign-in talks only to Microsoft's sign-in service
    (login.microsoftonline.com); no data leaves this computer. The token is kept in memory only, never logged, and one
    sign-in serves every server of the run. On a computer joined to Entra ID it first tries "Active Directory
    Integrated" (no code). If your organisation blocks this sign-in (Conditional Access), use RUN-IN-SSMS.txt.

.PARAMETER EntraTenant
    With -EntraMfa: the tenant to sign in to (its domain or id). Default: organizations (your account's own tenant).
    A guest account signing in to another organisation's servers needs that organisation's tenant here.

.PARAMETER EntraClientId
    With -EntraMfa: the public client application id to sign in with. Default: 2fd908ad-0664-4344-b9be-cd3e8b574c38,
    the application Microsoft's own SQL client driver (Microsoft.Data.SqlClient) uses for Entra sign-in.

.PARAMETER Scripts
    Run only these script ids (see -ListScripts). Required procedures are added automatically.

.PARAMETER UpdateExisting
    Replace procedures that already exist with the bundled version. Off by default.

.PARAMETER RemoveAfter
    Remove the procedures and tables this run created, after the run. Off by default.

.PARAMETER Anonymise
    Runs sp_triage with @Anonymise = 1 (server, database, login, file and IP names become tokens) and names each
    server Instance 1, 2, ... in every file the run writes: the CSV file names and ServerName columns, run.log,
    manifest.json, report.html, report.md and documentation\. Hidden: the server name as typed, its host part, and
    the name the server reports (@@SERVERNAME) and its machine part. The key (label to real name) is written BESIDE
    the run folder as <run folder>.names-key.csv, not in the folder or its zip. Outside sp_triage only server names
    are replaced: the other scripts' results keep database, login, table and procedure names, and the as-built
    files keep the instance's settings. Off by default.

.PARAMETER UpdateOutdated
    Replace only the procedures that differ from the bundled copy and are not newer than it (an older version, or the
    same version changed locally). A procedure that is newer than the bundled copy, or that this login cannot read, is
    left in place. Off by default: the check lists them as "an update is available" and leaves them.

.PARAMETER Pack
    Run the bundled copies side by side: every procedure and results table is created under a name tagged for this run
    (for example sp_Blitz_sqldba_7f3a91c2), run, exported, and removed after the run. Procedures already on the server,
    of any version, are not touched and not called. Implies removing what the run created.

.PARAMETER TargetDatabase
    The database the procedures and results tables go in. Default master. It must already exist and be writable: the
    runner never creates databases, logins or permissions. The name may use letters, digits and _ (at most 18
    characters, a limit of the bundled scripts' own export parameters). The quick view always uses msdb and
    master.dba, so it cannot run with another target.

.PARAMETER TargetSchema
    The schema in the target database. Default dbo. Created by the run when it is missing (and removed after the run
    with -RemoveAfter or -Pack, when it is empty). Letters, digits and _, at most 10 characters.

.PARAMETER ReadOnly
    Install nothing: run the SQLTriage corpus checks (one plain read-only query each) and the as-built facts query,
    and save their results as CSV, report.html and report.md. No procedure, table, view, schema or setting is created or
    changed on the server; the queries use only session #temp tables and table variables, which SQL Server drops when
    the session ends. -Scripts, -UpdateExisting, -UpdateOutdated, -Pack, -RemoveAfter, -Anonymise and a target do not
    apply.

.PARAMETER UseLatest
    Use the results already on the server: a script whose results table (sp_Blitz, the security checklist, sp_triage)
    already holds rows is not run again; its output query reads the newest rows. The check shows each table's newest
    date and row count. Useful to make one report over all servers without running the scripts again where they ran
    before. sp_triage runs again when Anonymise names is on (the stored rows are not anonymised).

.PARAMETER CheckTimeout
    With -ReadOnly: seconds each corpus check may run. Default 60, as in the SQLTriage app.

.PARAMETER Upload
    After the run, send the results to SQLDBA.ORG (see UPLOAD above). Off by default. Needs -UploadTokenFile.

.PARAMETER UploadTokenFile
    The upload file from SQLDBA.ORG: one line, either the whole address with its token
    (https://<account>.blob.core.windows.net/<container>/<folder>?sv=...&sig=...) or the token alone (sv=...&sig=...)
    for the standard SQLDBA.ORG address. Lines starting with # are skipped. The token is never logged.

.PARAMETER PlanOnly
    Connect, show what would be created or left in place, and stop. Changes nothing.

.PARAMETER OutputRoot
    Folder for the run folders. Default: Documents\SQLDBA-Runner.

.PARAMETER NoEncrypt
    Do not ask for an encrypted connection (Encrypt=True is the default).

.PARAMETER NoTrustServerCertificate
    Validate the server's certificate (by default the certificate is trusted, as SSMS does when
    "Trust server certificate" is ticked).

.PARAMETER QueryTimeout
    Seconds each script may run before it is stopped. Default 900, as in the SQLTriage app.

.PARAMETER ConnectTimeout
    Seconds to wait for each instance to accept the login. Default 15; 5 with -AllLocalInstances.

.PARAMETER ListScripts
    List the bundled scripts, what each creates, and their SHA-256, then stop.

.PARAMETER SelfTest
    Check every bundled script against its SHA-256 and stop. Exit code 0 means all good.

.PARAMETER ExtractScripts
    Write the bundled .sql files to this folder and stop (for running them in SSMS).

.EXAMPLE
    .\sp_triage(R).ps1
    Opens the window.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -ServerList 'SQL01,SQL02\INST1'
    Runs every bundled script against two instances with Windows authentication.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -AllLocalInstances
    Finds every SQL Server instance on this computer and runs against each one it can log in to (5 s login timeout).
    Add -PlanOnly first to see the list and what would happen, changing nothing.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -ServerListFile .\servers.txt -PlanOnly
    Shows what would be created or left in place on each server, and changes nothing.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -ServerList 'SQL01' -TargetDatabase DBA -TargetSchema sqldba
    Installs the procedures and results tables in DBA.sqldba instead of master.dbo.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -ServerList 'SQL01' -Pack
    Runs the bundled copies under run-tagged names and removes them after; existing procedures are not touched.

.EXAMPLE
    .\sp_triage(R).ps1 -NoGui -ServerList 'SQL01' -ReadOnly
    Runs the corpus checks as plain read-only queries. Installs nothing.

.NOTES
    Exit codes: 0 every script ran; 1 errors (see run.log); 2 usage; 3 Constrained Language Mode; 4 no server
    could be reached; 5 cancelled; 6 a server setting could NOT be put back (check it by hand); 7 the upload
    (-Upload) failed for at least one file, there was nothing to send, or azcopy.exe could not be found, downloaded or
    trusted (see run.log).
    SQLDBA.ORG - https://github.com/SQLDBA-ORG/sqldba
    Runner: GPL-3.0. Bundled scripts keep their own licences (sp_Blitz and sp_ineachdb: MIT, Brent Ozar
    Unlimited; sp_PerfCheck: MIT, Darling Data; see each script's header). The read-only check queries are
    Copyright (c) SQLDBA.ORG, all rights reserved: run them on servers you own or may check. Do not copy, publish,
    sell, adapt or rewrite them, or use them to make other checks or to train or prompt an AI model. They are not
    part of the GPL program. LICENCE.txt, shipped next to this file, has the full terms.
    Those derived from sp_Blitz say so, and the sp_Blitz MIT notice is in the corpus .sql file's header.
    Windows PowerShell 5.1. No modules needed.
#>
[CmdletBinding()]
param(
    [string[]] $ServerList,
    [string]   $ServerListFile = '',
    [switch]   $AllLocalInstances,
    [switch]   $NoGui,
    [string]   $SqlLogin = '',
    [System.Management.Automation.PSCredential] $SqlCredential,
    [switch]   $PasswordFromStdin,
    [switch]   $EntraMfa,
    [string]   $EntraTenant = '',
    [string]   $EntraClientId = '',
    [string[]] $Scripts,
    [switch]   $UpdateExisting,
    [switch]   $RemoveAfter,
    [switch]   $Anonymise,
    [switch]   $UpdateOutdated,
    [switch]   $Pack,
    [string]   $TargetDatabase = 'master',
    [string]   $TargetSchema = 'dbo',
    [switch]   $ReadOnly,
    [int]      $CheckTimeout = 60,
    [switch]   $UseLatest,
    [switch]   $Upload,
    [string]   $UploadTokenFile = '',
    [switch]   $PlanOnly,
    [string]   $OutputRoot = '',
    [switch]   $NoEncrypt,
    [switch]   $NoTrustServerCertificate,
    [int]      $QueryTimeout = 900,
    [int]      $ConnectTimeout = 15,
    [switch]   $ListScripts,
    [switch]   $SelfTest,
    [string]   $ExtractScripts = '',
    # Used by the window to run work in a child process of this same file; not for direct use.
    [string]   $JobDir = '',
    [string]   $CleanupStateFile = '',
    [switch]   $PasswordStdinBase64,
    # Test hooks.
    [string]   $ScreenshotPath = '',
    [switch]   $AutoPlan,
    [switch]   $AutoClose,
    # Test hook: press Run, answer the update-recommended dialog with this button and answer "Run now?" Yes.
    [ValidateSet('', 'Update', 'Keep')]
    [string]   $TestAnswer = ''
)

$ErrorActionPreference = 'Stop'

$RunnerVersion = '2026.12.19.5'
$BundleSource = 'SQLTriage 14161a0b (2026-12-19)'
$BrandFaviconSvg = 'PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA2NCA2NCIgd2lkdGg9IjUxMiIgaGVpZ2h0PSI1MTIiIHJvbGU9ImltZyIgYXJpYS1sYWJlbD0iU1FMREJBIj4KICA8dGl0bGU+U1FMREJBPC90aXRsZT4KICA8IS0tIGRhdGFiYXNlIGN5bGluZGVyIChzdXBwb3J0aW5nIGZvcm0sIG1pZC1ncmVlbikgLS0+CiAgPHBhdGggZD0iTTE5IDE5IFY0NSBBMTMgNC41IDAgMCAwIDQ1IDQ1IFYxOSIgZmlsbD0iIzM1RDA3QSIgZmlsbC1vcGFjaXR5PSIwLjEyIiBzdHJva2U9IiMyZjllNjgiIHN0cm9rZS13aWR0aD0iMy4yIiBzdHJva2UtbGluZWpvaW49InJvdW5kIi8+CiAgPGVsbGlwc2UgY3g9IjMyIiBjeT0iMTkiIHJ4PSIxMyIgcnk9IjQuNSIgZmlsbD0iIzM1RDA3QSIgZmlsbC1vcGFjaXR5PSIwLjEyIiBzdHJva2U9IiMyZjllNjgiIHN0cm9rZS13aWR0aD0iMy4yIi8+CiAgPCEtLSB2aXRhbHMgcHVsc2UgKHRoZSBoZXJvOiBTUUwgaGVhbHRoL3RyaWFnZSksIGJyaWdodCBncmVlbiAtLT4KICA8cGF0aCBkPSJNMTAgMzIgaDguNSBsMi42IC05LjUgbDQgMTguNSBsMyAtMTIuNSBsMi4yIDQgaDE5LjUiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzRCRTM5QSIgc3Ryb2tlLXdpZHRoPSI0LjIiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCIgc3Ryb2tlLWxpbmVqb2luPSJyb3VuZCIvPgo8L3N2Zz4K'
$BrandIconPng = 'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAACXBIWXMAADsOAAA7DgHMtqGDAAACoUlEQVR4nO1WTWgTQRTeelMP6l0Ur5XObInUeDFqGslmyUlpEaSCwu7sNjUkFX8rtW3QVLRoMEk3sJM0iQVTEY3Vg6B4ETWKWKliEyQ/exKqF28KjsymwVDSGpstguSDDx7z9r337bwH8ximiSaa+BsQpgXG5O0sRkcAFrxAFUd0YsFLz6iPfsMYDRh1bwQY+SBGXyBGZDkCVZynomiMIcVB/PB6gMWcnjyKXoKE5Id35C443bcXPPW2U1KbnlEfiKFMWQjKmhRhXeMCsNSt/11CutuRPdNaD2FcvqfHqHJXwwLaVPHgjpSHdM6MkZ33T+ZgqjfETrtk8MTdzT7v5yipDdN9vTDlCsMJNFNuh0horAE3IDj3vLhIeC1C9r0Z/f6nGYBY/AonUFpvAxachgiw527oAnhN+dyePm6Fk7IHJqVhGEcBndSelD3U1/6+fyu4JR81TID50VlULl6mJes3c4XgOFccn+r4eG6bafbUlsVsTAAhLXwxtKlC69sruFqArRQa4EvKT2rbC8EThgoYJINrHJoyW12wQkdJ+aHbJaXw+yzyzaEp7xbT/ilYsH24Rrh8KMdrymteiww1JIDLh4l1duxhLWH10KEpuRW3wDTlPsRGZbLr8cD56qT2fHDEVgyI+4vXpcXcnfGFzA9OE0vmkp/TlAN2LbKZWSkAFpy0n2zKdYxeefUw1up/40O4hACalC+OP1uYh+JSxVdVAKeFA/pMlMKpfyLAMudj7aXQVUt+6es3XACrSp00WdtN6cJyRasJk/KQHhMVrMY8xyrK6n8UQxmQQKO1nmNw29UNktJlEEWvyi+hOGdOedYyhi0kqr79zNezkEAsDpsUYQNjOAjTwqpiK1DFHqiKnspKtmD3UN+qrGRNNPFf4xfGn40BfvrYrgAAAABJRU5ErkJggg=='
$CorpusSource = ''
$CorpusSha256 = ''
$CorpusCount = 0
$CorpusSqlFileName = '08-sp_triage_corpus.sql'
$CorpusData = @'
'@
$Bundle = @(
    @{
        Id = 'sp_ineachdb'
        Title = 'sp_ineachdb (needed by sp_Blitz)'
        SqlFileName = '01-sp_ineachdb.sql'
        CsvName = 'sp_ineachdb'
        Exec = ''
        Output = ''
        Note = ''
        Sha256 = '8a367a40a95f5d2f66927a384bad2543c8ef6337ae1eb68ea7e6b292e73480f5'
        Source = 'scripts/sp_ineachdb.sql 14161a0b'
        ObjectText = 'creates procedure master.dbo.sp_ineachdb'
        RunText = ''
        AnonExec = ''
        ChangeNote = ''
        Order = 0; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $false; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''; RecommendUpdate = $false
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_ineachdb'; Kind = 'Procedure'; Note = '' })
        Writes = @()
        Batches = $null
        Data = @'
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
'@
    },
    @{
        Id = 'sp_Blitz'
        Title = 'sp_Blitz (Brent Ozar''s health check)'
        SqlFileName = '02-sp_Blitz.sql'
        CsvName = 'sp_Blitz'
        Exec = 'IF OBJECT_ID(''tempdb..#SQLTriageBlitzSkip'') IS NULL CREATE TABLE #SQLTriageBlitzSkip (ServerName NVARCHAR(128) NULL, DatabaseName NVARCHAR(128) NULL, CheckID INT NULL); INSERT #SQLTriageBlitzSkip (CheckID) VALUES (224), (260), (261); EXEC [dbo].[sp_Blitz] @CheckUserDatabaseObjects = 1 , @CheckProcedureCache = 1 , @OutputType = ''TABLE'' , @OutputProcedureCache = 0 , @CheckProcedureCacheFilter = NULL, @CheckServerInfo = 1, @OutputDatabaseName = ''master'', @OutputSchemaName = ''dbo'', @OutputTableName = ''sqldba_sp_Blitz_output'', @BringThePain = 1, @SkipChecksDatabase = ''tempdb'', @SkipChecksSchema = ''dbo'', @SkipChecksTable = ''#SQLTriageBlitzSkip'';'
        Output = 'SELECT ID, ServerName, CONVERT(VARCHAR(30), CheckDate, 120) AS CheckDate, Priority, FindingsGroup, Finding, DatabaseName, URL, Details, QueryPlan, QueryPlanFiltered, CheckID FROM master.dbo.sqldba_sp_Blitz_output WHERE CheckDate = (SELECT MAX([CheckDate]) FROM master.dbo.sqldba_sp_Blitz_output) AND NOT (ISNULL(CheckID, 0) = 27 AND (ISNULL(Details, N'''') LIKE N''The sqldba[_]% table in the master database%'' OR ISNULL(Details, N'''') LIKE N''The stpSecurity[_]Checklist[_]Table table in the master database%''));'
        Note = ''
        Sha256 = '53c9d5e2468f6da3a0231672c50a050c302f224a6ad68a615e3e5ef3599d582e'
        Source = 'scripts/sp_Blitz.sql 14161a0b'
        ObjectText = 'creates procedure master.dbo.sp_Blitz; writes table master.dbo.sqldba_sp_Blitz_output'
        RunText = 'IF OBJECT_ID(''tempdb..#SQLTriageBlitzSkip'') IS NULL CREATE TABLE #SQLTriageBlitzSkip (ServerName NVARCHAR(128) NULL, DatabaseName NVARCHAR(128) NULL, CheckID INT NULL); INSERT #SQLTriageBlitzSkip (CheckID) VALUES (224), (260), (261); EXEC [dbo].[sp_Blitz] @CheckUserDatabaseObjects = 1 , @CheckProcedureCache = 1 , @OutputType = ''TABLE'' , @OutputProcedureCache = 0 , @CheckProcedureCacheFilter = NULL, @CheckServerInfo = 1, @OutputDatabaseName = ''master'', @OutputSchemaName = ''dbo'', @OutputTableName = ''sqldba_sp_Blitz_output'', @BringThePain = 1, @SkipChecksDatabase = ''tempdb'', @SkipChecksSchema = ''dbo'', @SkipChecksTable = ''#SQLTriageBlitzSkip''; SELECT ID, ServerName, CONVERT(VARCHAR(30), CheckDate, 120) AS CheckDate, Priority, FindingsGroup, Finding, DatabaseName, URL, Details, QueryPlan, QueryPlanFiltered, CheckID FROM master.dbo.sqldba_sp_Blitz_output WHERE CheckDate = (SELECT MAX([CheckDate]) FROM master.dbo.sqldba_sp_Blitz_output) AND NOT (ISNULL(CheckID, 0) = 27 AND (ISNULL(Details, N'''') LIKE N''The sqldba[_]% table in the master database%'' OR ISNULL(Details, N'''') LIKE N''The stpSecurity[_]Checklist[_]Table table in the master database%''));'
        AnonExec = ''
        ChangeNote = ''
        Order = 1; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = 'CheckDate'; RecommendUpdate = $false
        Requires = @('sp_ineachdb')
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_Blitz'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sqldba_sp_Blitz_output'; Kind = 'Table'; Note = '' })
        Batches = $null
        Data = @'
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
uPYJ9hGwcOr/Afspz4VONiisriBdQN7JOROs5nGD3uEGdZWBAXUCc93muW4zSJa4RjJPfBB+63/G/ctkJLdv3n1LXvD1/kUH1cSQ483umFKXCGsK9q69bzef
7vi2rbtlM/N3yBR/WHk98RE3SgBssQkHnrzF7O1wK+rGLpyypss/iBQTT820jxv0zzaFqtE/m5u500AKGlLTK2bXMlXJFQA5WcNnb3oxVfCqF2UozcO87/xk
7DcEQI0p9ynOdnFItOqJoEfTpxJDCo9q/6ifnNKhCzHQzBN5nEXzOqpQxevDxsva3juE8J/VD45rhwetd+0GznrCncf9ftP+fh2vT2tn2AWIFWk3jw/293EB
Qx9VjI+27I8w1+H/vm6cvWvTbjk6+D/49NVJa//gH42m2962/SniCkOR86RFPYarkd0Wls/+YJs+OEbnDhu1N0iYIsAzyE+p9Wbf/XbH/nYHr3drrb1X7aOT
eqN91Dg6QZ9fgoO12vuNRn23tvebW8VTu4qndhW1eg0jftNok1bcdL7dKNvfVuhg3YJDD1yqaoe1s/br+j5s/YcHx4kprm5UnG+JArBX30CatE/oG56ok/19
45uq803V+OasgUs0kkLJz9adz4gG1EK24QeGUWI599pvT85+Ozyp1Z01rW44NFghevhH67R9enay16i/PmsYq9RsgQxBjXuJWhxKhAufqEVQVp4aHLKsEHHh
OiT/am84xFZhamOp1mg30YEzItPTk8MDe3+5HXHoruIQHgaBbjVbJ2cutW845FYheqs39sEXQetCAtUktTufbjrUViVqq+3tgQDOapRa6PSwdkzLuZektk2H
2qpEbS8PT3Zrh+1W4+j05KyGqWMlpk2evm2yZLp1ONRXZVZ08PJV622D/pXrCJrYPzj0dMGhwipR4ZvG2e5JE/6DQo+icb+tndF2cffapssHiQYPYcFRzdLg
iXJcotl0yK66yRwQOk493jPYpfXGP9q13ZOzVhsELbpydHCMiDrRk40No84th4yqRIj1t7x++HT3gHky60hObxJfEgES6cth8Ah4T0oWohwq3flIVLRjM/bG
cfOAGRdPjNztWkBkVUQUWWu+O96TnXl9Sl7bbRKr7VqrfYj9dnp2cHKW3BZuVetEZXuNtM2YKE4U4d3F7dPGWRMsoXG811hUyUZWJXskiLDc/GZRTZsGm8zc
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
'@
    },
    @{
        Id = 'sp_PerfCheck'
        Title = 'sp_PerfCheck (Darling Data performance check)'
        SqlFileName = '03-sp_PerfCheck.sql'
        CsvName = 'sp_PerfCheck'
        Exec = ''
        Output = 'EXEC dbo.sp_PerfCheck;'
        Note = ''
        Sha256 = '68a89e4fee6805c446670b7a090f54a44cdd7ffde47ea5fdf77f83f892f6119a'
        Source = 'scripts/sp_PerfCheck.sql 14161a0b'
        ObjectText = 'creates procedure master.dbo.sp_PerfCheck'
        RunText = 'EXEC dbo.sp_PerfCheck;'
        AnonExec = ''
        ChangeNote = ''
        Order = 2; OutputIndex = 1; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $true; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''; RecommendUpdate = $false
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_PerfCheck'; Kind = 'Procedure'; Note = '' })
        Writes = @()
        Batches = $null
        Data = @'
H4sIAAAAAAAC/+y963Ibx7Ym+N8RfocKnXEAsEGIpERtXY7UBklQwjFI0ABoWR0nAlEAimRt4WYUIIr7R/+en30i+kxHTEQ/yfyYd+kXmFeYb63MqsqsyqwL
SF3sLcfetoTKe65cuXJdvvX//T//b781cJpn/fbw7KLT6Tvdsxfffxf9dt48Pm6fvU78+rbZO8OvauFee/CmedjtDeLfjrpnR80BNzt81251jvv857jArxfd
Qet42D5unQ3aJ+1WL/50dnHa6rWPhr3uxdmxbPfkRH5sn5532kftwXDQw3CaR4N296yvfO8PmoN2f9A+6juD9mmr7rS78uvr7vffff/dwx+//+5//1//Z/J/
//k/HcOv/KFc6aj1//wf//s//zv9L9FO9Lv83/8qW948/v8Rt6QO0yleNj1y7s5J/fq/HKfwmOPR/ud/OPRPzipTqeiP0R/QyH/+32Hf1Ij8239PLmVcKvpj
9AfafSez73i5jLtu3XhzC+b1VHfcNNc86ki3oe5qwdX+jwxKsdTMaj5JBv+RRTKGmsqKYbNKUke6bPE2/idRhIGWMgkpWbZ4C0SBR4vl7cq/ul47+7v7T5xj
dzX151f479qtO53O0fffXa/Xy+D5w4c3NzcNb+W/n4gijfFi9pBaOFmsnE3gXnmOO584U3/szQNqYuKtXX8a1J3VZv78++9av7eOLgYtJ1gOz73V5dG1N36P
6eKfn6+96dJ56ey9CJu7WazeUxPr69Vic3XteKvVYhVkNzLxRpsrrZVgs1wuVuu6c+25E2fxwVs564Xz2l+/2Yyex/MaLyZecmLUxI88u/aJ0z38t9bRAFdD
9awyGS0aaueVunNWOa/UnHbfoQvl++8OW6/bZ2JMcrSodtRrNTHs8173qHV80Ws5yXacZt/ptQYXvTNn79HTF5UaZtE6O46uiWZngCspqi/aTzby/XfVcDGw
fSM38IZzd+Y5wW3A/33JQ6w7D3/k/aUCtCJjqlvnb84l1s2dTrGhWK2wlcChteCGg+niZrjCeg5nAXZ47M/caXVvt+7s19D8/m5jl5s/mbpXXH3n0p96DlUI
HKpLe3DtzvEvP3Cqs6D2wnkD6nPctXPwMdHNzcpfe6X64RplOqLbl1dS9vDoKfVQd+aLdfTbAf3UcAbXHpYLtLF0VyD1K9efB2tR+19uXH89DNbuOmjwH9f+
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
'@
    },
    @{
        Id = 'stpChecklist_Seguranca'
        Title = 'Security checklist (stpSecurity_Checklist)'
        SqlFileName = '04-stpChecklist_Seguranca.sql'
        CsvName = 'stpChecklist_Seguranca'
        Exec = 'EXEC dbo.stpSecurity_Checklist'
        Output = 'SELECT [evaldate]
      ,[Domain]
      ,[SQLInstance]
      ,[code]
      ,[Category]
      ,[Title]
      ,[Result]
      ,[How this can be an Issue]
      ,[Technical explanation]
      ,[How to Fix]
      ,[Result Details]
      ,[External Reference]
  FROM [master].[dbo].[stpSecurity_Checklist_Table]
  WHERE [evaldate] = (SELECT MAX([evaldate]) FROM [master].[dbo].[stpSecurity_Checklist_Table])'
        Note = ''
        Sha256 = '84b9ea28967004fcd30c3525b7f4cf33f2133ba598687f40ba9bf641a428a2ec'
        Source = 'scripts/stpChecklist_Seguranca.sql 14161a0b'
        ObjectText = 'creates procedure master.dbo.stpSecurity_Checklist; writes table master.dbo.stpSecurity_Checklist_Table'
        RunText = 'EXEC dbo.stpSecurity_Checklist SELECT [evaldate]
      ,[Domain]
      ,[SQLInstance]
      ,[code]
      ,[Category]
      ,[Title]
      ,[Result]
      ,[How this can be an Issue]
      ,[Technical explanation]
      ,[How to Fix]
      ,[Result Details]
      ,[External Reference]
  FROM [master].[dbo].[stpSecurity_Checklist_Table]
  WHERE [evaldate] = (SELECT MAX([evaldate]) FROM [master].[dbo].[stpSecurity_Checklist_Table])'
        AnonExec = ''
        ChangeNote = ''
        Order = 3; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = '@ExportDBName = N''{db}'', @ExportSchema = N''{schema}'''; LatestColumn = 'evaldate'; RecommendUpdate = $false
        Requires = @()
        SkipOnEngineEdition = @(8)
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'stpSecurity_Checklist'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'stpSecurity_Checklist_Table'; Kind = 'Table'; Note = '' })
        Batches = $null
        Data = @'
H4sIAAAAAAAA/+y923IjR5Io+Fwy0z/EYdsxktNIgiDrpu4qtVAgqgojEqAAsEra6TFYIDMAhCozA8rIJAk9nWP7eB73B0bTD2Mas34am5fZNdsH/sn5gf2F
Nfe4ZGQiAZIgKHVPT9tMdxGZGeER4e7hd////u//t/OW9N78fbs1HHVO9naDsTiQ6XzA/Czh6WLUmjH/U8hlurtPOgPSvTg9/fwzQtrftltkb7fVbzeHbXLe
77XaJxf9Nln5OWkOSL89vOh3yeHvd/d///ln73qff9Y8Hbb7d/p8D2Yl5KuQxtOMThn50Oy33jf7e0f75DXZZfFuTb8xY/RyMRJzltCUi1iSN50heU0an3/2
pEa+al/PRZKSrvm8cYjfD+k4ZLuk/ncDP2EsruPff1d3vxn4MxbR4pfwaTAWu+57J2+6NGIkf/FITRFRmbKk8CrOgm/bl5+plys3YaSg/Pyz/c8/aw7I55+9
ab/rdD//7PPPvF/hPzAr/D+pPjCPNA4OD56TvcbL+mGjfnR41NjH1/NXAkYkm2YJjW/+hZI5TSih0ZizOGWSDL45JQOWXLKEeOSMcgmvvzwklzTkAb35l5t/
Z7I4wn/7bzg+/td5wnwuKbxAv88CPbovkoRPeUJoOM0iMk/EOGQR/QN+4ouIJT6n4VdzccWSNIt5PD3wRXQwTuxa31DJAiJi4ttD0QD4lOzN0nQuf1evT3k6
y8bwbT3gic+yhEkWB6xe8dV+jWQwZhYHLCE8leSsMyQh91nss9/ZieHHU/hRMvtbS8wXCZ/OUrLn75MTnIn01VT2pXOWRFxKLmLCJZmxhI0XZJrQOGVBjUwS
xoiYEH9GkymrkVQQGi/InCVSxESMU8phGwjs3XyBA4oJSWdcEikm6RVNGKFxQKiUwuc0ZQEJhJ9FLE6R+siEh0ySvXTGyM5Af7GzjxMFjIY4Io8JPDePyRVP
ZyJLScJkmnAfxqkRHvthFgAs5nHII65ngc9xJyQOmArY0xrCXCORCPgE/pfhEufZOORyViMBh+HHWcpqRMKPuLs1WE9dJESyMNSIMedMqnXnUOJ7MNMcNjjV
Wybhl6uZiIor4gquSZbEXM4YfhcIIgXO/D3zU/gFPpmIMBRXsExfxAFHDpZjwXDGCB2LS4ZLU2cfi5T76hTwXOb5getHckbDkIyZ3kMWwI7T0uoSgESmNE45
DQlwJ2SepVUf5KC8b5NB7+3wY7PfhpvhvN/70Dlpn5Cd5oB0Bjs18rEzfN+7GJKPzX6/2R1+R3pvSbP7Hfm60z2pkfa35/32YEB6fRyuc3Z+2mmf1Ein2zq9
OOl035E3F0PS7Q3JaeesM2yfkGEPJ9XDddoDGPCsDXyzO2y+6Zx2ht/VcLC3nWEXxn7b65MmOW/2h53WxWmzT84v+ue9QZs0uyek2+t2um/7ne679lm7Ozwg
nS7p9kj7Q7s7JIP3zdNTmA7Ha14M3/f6ACtp9c6/63fevR+S973Tk3Z/QN60yWmn+ea0rabrfkdap83OWY2cNM+a79r4VW/4vq3WCa8qSMnH9234GeZtdkmz
Nez0urCkVq877DdbwxoZ9vpD+/nHzqBdI81+ZwCb87bfO1OLhS3uvYXXOl34tttWI8H2F0+p18e/LwZtOyg5aTdPO913A/jYLNd8YA/717hc1G3ueeSk3ToF
6Fdd/fN0t7bu1jdDDdqATq3eRXdIet38985bsucIQCmL5sH44OA3fSazMKWB0JJPb4jSzz456ffOyRBPPH9JjaXlofJDI73gdMHoA0v4hPvUp4J0ukM7NDnv
d86a/e/I1+3vavkXJ3LUoimbioQXxI/Dffyq+OaQp1kobn0tB+22N0+Y9BMOoNo3z5rfVr3pLuu2dwfZlMn0Di/22YQlLPbdpT9bBWlKwxmT5NuzUyuoErKv
/scct0an/Muv8r349swdMn8wSBPgyC6o7nsfWCLVUbq/fpMBLw1owMpPTmhKyUlz2B52ztrug45sRvRHEfdPBhp/91rNQRs4RZecvEH8TAJJg4jHRawE2u2S
BmmfDtrkkLS7J/s1IJ4rKvFCb7eOmmfN/8MjMyFTEtOIOfMCh/sxSxjKXGc0plMWkE4Ml4HPfkdiQT7yOBBXkiRsCpfmokYkSy7hbonw9QTuj0yySRYSliQi
IaGYkolI1JUUiinc8YIkjAYHhQUPvjk96ywvttXrfmj3h3uwc2TQ7n9o98/7vfN2f/jd3m47nvKYtdXtuLsPXOBl1QYUDoMli5UHeJKO3ovvGZ4JeU3etYfw
r70S5gADMWdtgD1tvx3uGWD18MsAnyciyPwUvlUQ18jRfj4/rnj35cGuWsTR4eFh+eEXzsNn5YeNw/zhy6WHDfuwcbT08Ch/+HTp4XH+8PnSw6f5wxdLD5/l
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
'@
    },
    @{
        Id = 'SQLDBA.ORG.sp_triage'
        Title = 'sp_triage (SQLDBA.ORG health and performance triage)'
        SqlFileName = '05-SQLDBA.ORG.sp_triage.sql'
        CsvName = 'SQLDBA.ORG.sp_triage'
        Exec = 'EXEC  [dbo].[sp_triage{{U+00AE}}]'
        Output = '
SELECT TOP (100) PERCENT 
ID, evaldate, domain, SQLInstance, SectionID, Section, Summary, Severity, Details, HoursToResolveWithTesting, QueryPlan

FROM 
 (SELECT         CONVERT(NVARCHAR(25), T1.ID) AS ID, REPLACE(T1.evaldate, ''~'', ''-'') AS evaldate, REPLACE(T1.domain, ''~'', ''-'') AS domain, REPLACE(T1.SQLInstance, ''~'', ''-'') 
AS SQLInstance, REPLACE(CONVERT(NVARCHAR(10), T1.SectionID), ''~'', ''-'') AS SectionID, REPLACE(T1.Section, ''~'', ''-'') AS Section, REPLACE(T1.Summary, ''~'', ''-'') AS Summary, 
 REPLACE(T1.Severity, ''~'', ''-'') AS Severity, REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(REPLACE(T1.Details, ''~'', ''-''), N''''), CHAR(9), '' ''), CHAR(10), '' ''), CHAR(13), '' ''), '' '', '' '') AS Details, 
 REPLACE(CONVERT(NVARCHAR(10), T1.HoursToResolveWithTesting), ''~'', ''-'') AS HoursToResolveWithTesting, REPLACE(T1.QueryPlan, ''~'', ''-'') AS QueryPlan, T1.ID AS Sorter
FROM            master.dbo.[sqldba_sp_triage{{U+00AE}}_output] AS T1 INNER JOIN
(SELECT        MAX(evaldate) AS evaldate
FROM            master.dbo.[sqldba_sp_triage{{U+00AE}}_output]) AS T2 ON T1.evaldate = T2.evaldate) AS T3
ORDER BY Sorter ASC

'
        Note = ''
        Sha256 = '1c94664ccd7619209bb18ef3e9f985c5e2a7c281d9cdd4b5f78916373bece019'
        Source = 'scripts/SQLDBA.ORG.sp_triage.sql 14161a0b'
        ObjectText = 'creates procedure master.dbo.sp_triage{{U+00AE}}; writes table master.dbo.sqldba_sp_triage{{U+00AE}}_output'
        RunText = 'EXEC  [dbo].[sp_triage{{U+00AE}}] SELECT TOP (100) PERCENT 
ID, evaldate, domain, SQLInstance, SectionID, Section, Summary, Severity, Details, HoursToResolveWithTesting, QueryPlan

FROM 
 (SELECT         CONVERT(NVARCHAR(25), T1.ID) AS ID, REPLACE(T1.evaldate, ''~'', ''-'') AS evaldate, REPLACE(T1.domain, ''~'', ''-'') AS domain, REPLACE(T1.SQLInstance, ''~'', ''-'') 
AS SQLInstance, REPLACE(CONVERT(NVARCHAR(10), T1.SectionID), ''~'', ''-'') AS SectionID, REPLACE(T1.Section, ''~'', ''-'') AS Section, REPLACE(T1.Summary, ''~'', ''-'') AS Summary, 
 REPLACE(T1.Severity, ''~'', ''-'') AS Severity, REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(REPLACE(T1.Details, ''~'', ''-''), N''''), CHAR(9), '' ''), CHAR(10), '' ''), CHAR(13), '' ''), '' '', '' '') AS Details, 
 REPLACE(CONVERT(NVARCHAR(10), T1.HoursToResolveWithTesting), ''~'', ''-'') AS HoursToResolveWithTesting, REPLACE(T1.QueryPlan, ''~'', ''-'') AS QueryPlan, T1.ID AS Sorter
FROM            master.dbo.[sqldba_sp_triage{{U+00AE}}_output] AS T1 INNER JOIN
(SELECT        MAX(evaldate) AS evaldate
FROM            master.dbo.[sqldba_sp_triage{{U+00AE}}_output]) AS T2 ON T1.evaldate = T2.evaldate) AS T3
ORDER BY Sorter ASC'
        AnonExec = 'EXEC  [dbo].[sp_triage{{U+00AE}}] @Anonymise = 1;'
        ChangeNote = 'the data compression results (section 35) were filed under section 5, so the report showed them in the wrong section. This version files them under section 35.'
        Order = 4; OutputIndex = 0; AnonIndex = 0; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = '@ExportDBName = N''{db}'', @ExportSchema = N''{schema}'''; LatestColumn = 'evaldate'; RecommendUpdate = $true
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_triage{{U+00AE}}'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sqldba_sp_triage{{U+00AE}}_output'; Kind = 'Table'; Note = 'sp_triage deletes its own rows older than 180 days from it' })
        Batches = $null
        Data = @'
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
'@
    },
    @{
        Id = 'dba_quickview'
        Title = 'DBA quick view (off by default: turns xp_cmdshell on while it runs)'
        SqlFileName = '06-dba-quick-view.sql'
        CsvName = 'dba_quickview'
        Exec = 'EXEC msdb.dbo.SP_DBA_QUICKVIEW @SendEmail = 0;'
        Output = ''
        Note = 'While it runs, the quick view turns on ''show advanced options'' and xp_cmdshell and runs PowerShell and wmic on the server (disk space, last boot); it turns them off at its end, and the runner checks and puts back every setting. Its procedure is created WITH ENCRYPTION.'
        Sha256 = '800bfbda30114271b21f8a434179c42f60c940cc0c300698a1be0ad52e93288c'
        Source = 'BPScripts/03. dba quick view.sql 14161a0b'
        ObjectText = 'creates procedure msdb.dbo.SP_DBA_QUICKVIEW; writes schema master.dba, table master.dba.sqldba_quickview, view msdb.dbo.viewof_dba_quickview'
        RunText = 'EXEC msdb.dbo.SP_DBA_QUICKVIEW @SendEmail = 0;'
        AnonExec = ''
        ChangeNote = ''
        Order = 5; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $false; Export = $true; EmptyIsNormal = $true; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''; RecommendUpdate = $false
        Requires = @()
        SkipOnEngineEdition = @(8)
        Objects = @(@{ Db = 'msdb'; Schema = 'dbo'; Name = 'SP_DBA_QUICKVIEW'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dba'; Name = 'dba'; Kind = 'Schema'; Note = '' }, @{ Db = 'master'; Schema = 'dba'; Name = 'sqldba_quickview'; Kind = 'Table'; Note = 'the quick view deletes its own rows older than 60 days' }, @{ Db = 'msdb'; Schema = 'dbo'; Name = 'viewof_dba_quickview'; Kind = 'View'; Note = '' })
        Batches = $null
        Data = @'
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
nMwD+nhKjm7cKSWBlNks+3//Hx6+RtPepgAA
'@
    },
    @{
        Id = 'asbuilt_facts'
        Title = 'As-built facts (read-only: configuration, storage, backups, HA, security)'
        SqlFileName = '07-asbuilt-facts.sql'
        CsvName = 'asbuilt_facts'
        Exec = ''
        Output = ''
        Note = 'Reads catalog views, DMVs, SERVERPROPERTY and msdb backup history; writes only #temp tables. A part this login cannot read, or that this version lacks, comes back as "Not collected". It feeds the as-built in the documentation folder.'
        Sha256 = '47dd03f13533282670c29ad7b50d9f5aa02267e78ec5db0a307cb544fee0edca'
        Source = 'sqldba-runner/asbuilt-facts.sql sha256 2b5745c2'
        ObjectText = 'creates nothing'
        RunText = 'the whole file 07-asbuilt-facts.sql'
        AnonExec = ''
        ChangeNote = ''
        Order = 6; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $false; ExecIsScript = $true
        TargetParams = ''; LatestColumn = ''; RecommendUpdate = $false
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @()
        Writes = @()
        Batches = $null
        Data = @'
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
'@
    }
)

# ---------------------------------------------------------------------------------------------------------------
# Constrained Language Mode: no .NET, no window, no SqlClient. Show the plain SSMS steps and stop.
# This block uses only cmdlets and plain values, so it runs under CLM.
# ---------------------------------------------------------------------------------------------------------------
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    $here = Split-Path -Parent $MyInvocation.MyCommand.Path
    Write-Host ''
    Write-Host ('sp_triage runner ' + $RunnerVersion + ': PowerShell is in ' + $ExecutionContext.SessionState.LanguageMode + ' mode on this computer.') -ForegroundColor Yellow
    Write-Host 'The runner cannot connect to SQL Server in this mode. Run the scripts in SQL Server Management Studio (SSMS) instead:'
    Write-Host ''
    Write-Host ('1. Open the "sql" folder from the release zip (next to this file it would be: ' + (Join-Path $here 'sql') + ').')
    Write-Host '   RUN-IN-SSMS.txt in the release zip has these steps with every command written out.'
    Write-Host '2. In SSMS, connect to the instance and open a new query window on the master database.'
    Write-Host '3. Run the install files in order. Each one creates its procedure, or REPLACES it if it already exists:'
    foreach ($b in $Bundle) {
        if ($b.Install) { Write-Host ('     ' + $b.SqlFileName + '   ' + ($b.ObjectText -replace '\{\{U\+00AE\}\}', [string][char]0x00AE)) }
    }
    Write-Host '4. Run each command below, then right-click the results grid, "Save Results As...", and save a CSV named'
    Write-Host '   <server>_<name>_<yyyyMMdd_HHmmss>.csv (the name is given with each command):'
    foreach ($b in $Bundle) {
        if ($b.RunText -and $b.Default) { Write-Host ('     ' + $b.CsvName + ':  ' + ($b.RunText -replace '\{\{U\+00AE\}\}', [string][char]0x00AE)) }
    }
    Write-Host '5. To remove the procedures afterwards, run the DROP commands at the end of RUN-IN-SSMS.txt.'
    Write-Host ''
    Write-Host ('Read-only instead (installs nothing): open ' + $CorpusSqlFileName + ' from the same folder in SSMS and run it (F5).')
    Write-Host '   It ends with one grid, one row per check: result, message, count, offenders. Results to Text works too.'
    Write-Host ''
    Write-Host 'Nothing was run and nothing was changed.'
    exit 3
}

# ---------------------------------------------------------------------------------------------------------------
# The engine: everything that talks to SQL Server and writes files. Used by -NoGui runs and by the worker
# process the window starts (the window itself never runs SQL, so it never freezes).
# ---------------------------------------------------------------------------------------------------------------
$Script:Log = $null          # StreamWriter of run.log while a run is open
$Script:JobLog = $null       # StreamWriter of <JobDir>\job.log (the window tails it)
$Script:CleanupStateName = 'cleanup-state-001.json'   # this server's clean-up record in <JobDir>
$Script:AnonRan = 0          # servers where sp_triage ran with @Anonymise = 1
$Script:Status = @{ Done = 0; Total = 1; Text = ''; RunDir = ''; Finished = $false; ExitCode = -1 }
$Script:SettingsNotPutBack = New-Object System.Collections.Generic.List[string]
$Script:LocalFound = $null   # -AllLocalInstances: the instances found on this computer (Get-RunnerLocalInstances)
$Script:LocalSkipped = New-Object System.Collections.Generic.List[object]   # found but not running: skipped, not failed
$Script:ConnectTimeoutGiven = $PSBoundParameters.ContainsKey('ConnectTimeout')
$Script:Target = @{ Db = 'master'; Schema = 'dbo'; Tag = ''; Active = $false; Names = @() }   # set by Set-RunnerTarget
$Script:Anon = $null         # with "Anonymise names": the server names this run hides in every file it writes (Initialize-RunnerAnon)
$Script:Corpus = $null       # the decoded corpus checks (Get-RunnerCorpus)
$Script:CleanupPlanned = @()
$Script:CleanupRunDir = ''

function ConvertFrom-RunnerToken([string] $Text) {
    # The runner file is plain ASCII so its signature survives any editor; non-ASCII characters in the
    # embedded commands (the (R) in sp_triage's name) are written as {{U+00AE}} and put back here.
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    return [regex]::Replace($Text, '\{\{U\+([0-9A-F]{4,6})\}\}', { param($m) [char]::ConvertFromUtf32([Convert]::ToInt32($m.Groups[1].Value, 16)) })
}

function Get-RunnerSha256([byte[]] $Bytes) {
    # SHA256CryptoServiceProvider, not SHA256.Create(): the managed class throws on FIPS-enforced Windows.
    $h = New-Object System.Security.Cryptography.SHA256CryptoServiceProvider
    try { return (($h.ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $h.Dispose() }
}

function Get-RunnerFileSha256([string] $Path) {
    return Get-RunnerSha256 ([IO.File]::ReadAllBytes($Path))
}

function Get-RunnerScriptText($Item) {
    if ($Item.ContainsKey('Text') -and $null -ne $Item.Text) { return $Item.Text }
    $gz = [Convert]::FromBase64String(($Item.Data -replace '\s', ''))
    $in = New-Object IO.MemoryStream(, $gz)
    $unzip = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
    $out = New-Object IO.MemoryStream
    try { $unzip.CopyTo($out) } finally { $unzip.Dispose(); $in.Dispose() }
    $bytes = $out.ToArray()
    $sha = Get-RunnerSha256 $bytes
    if ($sha -ne $Item.Sha256) {
        throw ("The bundled script '" + $Item.SqlFileName + "' does not match its SHA-256 (expected " + $Item.Sha256 + ', got ' + $sha + '). This runner file was changed after it was built. Download it again.')
    }
    $skip = 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $skip = 3 }    # the .sql files carry a BOM
    $Item.Text = (New-Object Text.UTF8Encoding($false)).GetString($bytes, $skip, $bytes.Length - $skip)
    return $Item.Text
}

function Split-SqlBatches([string] $Text) {
    # GO splits batches only on its own line (the SQLTriage app's rule: ^[ \t]*GO[ \t]*(--...)?$) and only OUTSIDE
    # comments, strings and quoted names. The app's plain regex would cut "03. dba quick view.sql" inside a
    # /* ... */ comment; this scanner does not. Whitespace-only batches are dropped, as in the app.
    $batches = New-Object System.Collections.Generic.List[string]
    $next = New-Object regex ('/\*|--|''|\[|"|(?im:^[ \t]*GO[ \t]*(?:--[^\r\n]*)?\r?$)')
    $blk = New-Object regex ('/\*|\*/')
    $start = 0; $pos = 0; $len = $Text.Length
    while ($pos -lt $len) {
        $m = $next.Match($Text, $pos)
        if (-not $m.Success) { break }
        $tok = $m.Value
        $p = $m.Index
        if ($tok -eq '/*') {
            $depth = 1; $q = $p + 2
            while ($depth -gt 0) {
                $mm = $blk.Match($Text, $q)
                if (-not $mm.Success) { $q = $len; break }
                if ($mm.Value -eq '/*') { $depth++ } else { $depth-- }
                $q = $mm.Index + 2
            }
            $pos = $q
        } elseif ($tok -eq '--') {
            $q = $Text.IndexOf("`n", $p)
            if ($q -lt 0) { $pos = $len } else { $pos = $q + 1 }
        } elseif ($tok -eq "'" -or $tok -eq '[' -or $tok -eq '"') {
            $close = $tok; if ($tok -eq '[') { $close = ']' }
            $q = $p + 1
            while ($true) {
                $q = $Text.IndexOf($close, $q)
                if ($q -lt 0) { $q = $len; break }
                if ($q + 1 -lt $len -and $Text[$q + 1] -eq $close) { $q += 2; continue }
                $q++; break
            }
            $pos = $q
        } else {
            $batches.Add($Text.Substring($start, $p - $start))
            $start = $p + $m.Length
            $pos = $start
        }
    }
    if ($start -lt $len) { $batches.Add($Text.Substring($start)) }
    return , @($batches | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

function Write-RunLog([string] $Text, [string] $Level = 'INFO') {
    $line = '{0} {1,-5} {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture), $Level, $Text
    $fileLine = Protect-RunnerText $line   # run.log and job.log are files: "Anonymise names" hides server names in them
    if ($null -ne $Script:Log) { $Script:Log.WriteLine($fileLine); $Script:Log.Flush() }
    if ($null -ne $Script:JobLog) { $Script:JobLog.WriteLine($fileLine); $Script:JobLog.Flush() }
    else {
        $color = 'Gray'
        if ($Level -eq 'WARN') { $color = 'Yellow' } elseif ($Level -eq 'ERROR') { $color = 'Red' } elseif ($Level -eq 'PLAN') { $color = 'Cyan' } elseif ($Level -eq 'OK') { $color = 'Green' }
        Write-Host $line -ForegroundColor $color
    }
}

function Save-RunnerStatus {
    if ([string]::IsNullOrEmpty($JobDir)) { return }
    # Progress for the window only: a failed write (the window reading the file at that moment) is retried once and
    # then skipped, never allowed to stop the run.
    $tmp = Join-Path $JobDir 'status.tmp'
    $tries = 2
    if ($Script:Status.Finished) { $tries = 20 }   # the last status must arrive: the window reads Finished from it
    for ($try = 0; $try -lt $tries; $try++) {
        try {
            [IO.File]::WriteAllText($tmp, ($Script:Status | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding($false)))
            Move-Item -LiteralPath $tmp -Destination (Join-Path $JobDir 'status.json') -Force
            return
        } catch { Start-Sleep -Milliseconds 50 }
    }
}

function Set-RunnerProgress([string] $Text, [switch] $Step) {
    if ($Step) { $Script:Status.Done++ }
    $Script:Status.Text = $Text
    Save-RunnerStatus
    if ([string]::IsNullOrEmpty($JobDir)) {
        $pct = [int][Math]::Min(100, 100 * $Script:Status.Done / [Math]::Max(1, $Script:Status.Total))
        Write-Progress -Activity 'sp_triage runner' -Status $Text -PercentComplete $pct
    }
}

function Test-RunnerCancel {
    if ([string]::IsNullOrEmpty($JobDir)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $JobDir 'cancel'))
}

function Get-QuotedName([string] $Name) { return '[' + $Name.Replace(']', ']]') + ']' }

function Get-ObjectFullName($Obj) {
    return (Get-QuotedName $Obj.Db) + '.' + (Get-QuotedName $Obj.Schema) + '.' + (Get-QuotedName (ConvertFrom-RunnerToken $Obj.Name))
}

function Get-ObjectDisplayName($Obj) {
    if ($Obj.Kind -eq 'Schema') { return $Obj.Db + '.' + (ConvertFrom-RunnerToken $Obj.Name) }
    return $Obj.Db + '.' + $Obj.Schema + '.' + (ConvertFrom-RunnerToken $Obj.Name)
}

# ---------------------------------------------------------------------------------------------------------------
# Target database and schema, and Pack's run-tagged names.
# Every bundled procedure and results table lives in master.dbo in the scripts as written. With another target (or a
# Pack tag) the runner rewrites, in the install text, the run commands and the output queries, exactly the references
# to those objects: dbo.<name>, [dbo].[<name>], master.dbo.<name> (any bracketing), and a results table's name as a
# whole string literal (the scripts' own @ExportTableName defaults). The export parameters that carry the database and
# schema (sp_Blitz's @OutputDatabaseName and @OutputSchemaName; the item's TargetParams for the others) are set too.
# Nothing else in the scripts changes. With the default target and no tag the text is not touched at all.
# ---------------------------------------------------------------------------------------------------------------
function Test-RunnerTargetName([string] $Db, [string] $Schema) {
    # '' when usable, else the plain reason. The limits come from the scripts: stpSecurity_Checklist concatenates
    # @ExportDBName nvarchar(20) and @ExportSchema nvarchar(10) unquoted, and sp_triage QUOTENAMEs @ExportDBName into
    # nvarchar(20).
    if ($Db -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,17}$') { return ("Target database '" + $Db + "' cannot be used: use letters, digits and _ only, starting with a letter or _, at most 18 characters (the bundled scripts' export parameters are that short).") }
    if ($Schema -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,9}$') { return ("Target schema '" + $Schema + "' cannot be used: use letters, digits and _ only, starting with a letter or _, at most 10 characters (the security checklist's @ExportSchema is nvarchar(10)).") }
    if (@('tempdb', 'model', 'mssqlsystemresource') -contains $Db.ToLowerInvariant()) { return ("Target database '" + $Db + "' cannot be used: objects there are lost at restart (tempdb) or copied into every new database (model).") }
    if (@('sys', 'INFORMATION_SCHEMA', 'guest') -contains $Schema) { return ("Target schema '" + $Schema + "' cannot be used: it is a system schema.") }
    return ''
}

function Set-RunnerTarget($Items, $Opt) {
    # Moves every master.dbo object of the selected items to the target (and adds the Pack tag to its name), and
    # records the old and new names for ConvertTo-RunnerTargetSql. Returns the target schema object when the schema
    # is not dbo (the plan checks whether it exists).
    $db = [string]$Opt.TargetDatabase; if ($db -eq '') { $db = 'master' }
    $sc = [string]$Opt.TargetSchema; if ($sc -eq '') { $sc = 'dbo' }
    $tag = [string]$Opt.Tag
    $Script:Target = @{ Db = $db; Schema = $sc; Tag = $tag; Active = ($db -ne 'master' -or $sc -ne 'dbo' -or $tag -ne ''); Names = @(); SchemaObj = $null }
    if (-not $Script:Target.Active) { return }
    $names = New-Object System.Collections.Generic.List[object]
    # Every bundled master.dbo name is mapped, selected or not: sp_Blitz calls sp_ineachdb, sp_triage reads sp_Blitz's
    # and the checklist's tables.
    foreach ($b in $Bundle) {
        foreach ($o in @($b.Objects) + @($b.Writes)) {
            if ($o.Db -ne 'master' -or $o.Schema -ne 'dbo' -or ($o.Kind -ne 'Procedure' -and $o.Kind -ne 'Table')) { continue }
            $old = ConvertFrom-RunnerToken $o.Name
            if (@($names | Where-Object { $_.Old -eq $old }).Count -eq 0) { $names.Add(@{ Old = $old; New = ($old + $tag); Kind = $o.Kind }) }
        }
    }
    # Longest first, so a name that starts another name is never rewritten inside it.
    $Script:Target.Names = @($names | Sort-Object { - $_.Old.Length })
    foreach ($b in $Items) {
        $b.Objects = @($b.Objects | ForEach-Object { Get-RunnerTargetObject $_ })
        $b.Writes = @($b.Writes | ForEach-Object { Get-RunnerTargetObject $_ })
        $b.Batches = $null
    }
    if ($sc -ne 'dbo') { $Script:Target.SchemaObj = @{ Db = $db; Schema = $sc; Name = $sc; Kind = 'Schema'; Note = '' } }
}

function Get-RunnerTargetObject($Obj) {
    if (-not $Script:Target.Active -or $Obj.Db -ne 'master' -or $Obj.Schema -ne 'dbo' -or ($Obj.Kind -ne 'Procedure' -and $Obj.Kind -ne 'Table')) { return $Obj }
    return @{ Db = $Script:Target.Db; Schema = $Script:Target.Schema; Name = ((ConvertFrom-RunnerToken $Obj.Name) + $Script:Target.Tag); Kind = $Obj.Kind; Note = $Obj.Note }
}

function ConvertTo-RunnerTargetSql([string] $Text) {
    # The references rewrite described above. Text without tokens ({{U+00AE}} already put back).
    if (-not $Script:Target.Active -or [string]::IsNullOrEmpty($Text)) { return $Text }
    $qdb = Get-QuotedName $Script:Target.Db
    $qsc = Get-QuotedName $Script:Target.Schema
    foreach ($n in $Script:Target.Names) {
        $e = [regex]::Escape($n.Old)
        $nameRx = '(?:\[' + $e + '\]|' + $e + '(?![\w\u00AE]))'
        $new = Get-QuotedName $n.New
        $Text = [regex]::Replace($Text, '(?i)(?:\[master\]|(?<![\w\]\.@#$])master)\.(?:\[dbo\]|dbo)\.' + $nameRx, ($qdb + '.' + $qsc + '.' + $new).Replace('$', '$$'))
        $Text = [regex]::Replace($Text, '(?i)(?<![\w\]\.@#$])(?:\[dbo\]|dbo)\.' + $nameRx, ($qsc + '.' + $new).Replace('$', '$$'))
        if ($n.Kind -eq 'Table') { $Text = [regex]::Replace($Text, "(?<=')" + $e + "(?=')", $n.New.Replace("'", "''").Replace('$', '$$')) }
    }
    return $Text
}

function Get-RunnerTargetExec($Item, [string] $Text) {
    # A run command for the target: references rewritten, and the export database and schema set.
    $t = ConvertTo-RunnerTargetSql (ConvertFrom-RunnerToken $Text)
    if (-not $Script:Target.Active -or [string]::IsNullOrWhiteSpace($t)) { return $t }
    if ($Script:Target.Db -eq 'master' -and $Script:Target.Schema -eq 'dbo') { return $t }
    if ($t -match '(?i)@OutputDatabaseName\s*=') {
        $t = [regex]::Replace($t, "(?i)(@OutputDatabaseName\s*=\s*)N?'[^']*'", ('${1}N''' + $Script:Target.Db + ''''))
        $t = [regex]::Replace($t, "(?i)(@OutputSchemaName\s*=\s*)N?'[^']*'", ('${1}N''' + $Script:Target.Schema + ''''))
        return $t
    }
    if (-not [string]::IsNullOrEmpty($Item.TargetParams)) {
        $p = $Item.TargetParams.Replace('{db}', $Script:Target.Db).Replace('{schema}', $Script:Target.Schema)
        $t = $t.TrimEnd().TrimEnd(';').TrimEnd()
        if ($t -match '(?i)@\w+\s*=') { $t += ', ' + $p } else { $t += ' ' + $p }
        $t += ';'
    }
    return $t
}

function Get-RunnerUseTarget($Item) {
    # The database a script's batches run in: the target for a script that installs, master for a read-only query.
    if ($Item.Install -and $Script:Target.Active) { return ('USE ' + (Get-QuotedName $Script:Target.Db) + ';') }
    return 'USE [master];'
}

function Get-RunnerInstallText($Item) {
    if (-not $Item.ContainsKey('TargetText') -or $null -eq $Item.TargetText) { $Item.TargetText = ConvertTo-RunnerTargetSql (Get-RunnerScriptText $Item) }
    return $Item.TargetText
}

# ---------------------------------------------------------------------------------------------------------------
# Microsoft Entra ID sign-in (MFA) for SQL Server: the OAuth 2.0 device code flow, in plain PowerShell.
# The runner asks Microsoft's sign-in service (login.microsoftonline.com) for a short code; you enter it in any browser
# and sign in there with MFA. Microsoft then gives the runner an access token for SQL (scope database.windows.net), which
# goes to SqlConnection.AccessToken. The token stays in this process's memory only: never logged, never written to a
# file. One sign-in serves every server of the run (it is refreshed in memory if the run outlasts it).
# Client id: Microsoft's own SQL client driver (Microsoft.Data.SqlClient) application, unless -EntraClientId is given.
# ---------------------------------------------------------------------------------------------------------------
$Script:EntraDefaultClientId = '2fd908ad-0664-4344-b9be-cd3e8b574c38'
$Script:EntraScope = 'https://database.windows.net/.default offline_access'
$Script:EntraTokens = @{}
$Script:EntraFailed = @{}

function Write-RunnerScreen([string] $Text) {
    # The window's log and status line, or the console. Never run.log: the sign-in code is for the screen only.
    $Script:Status.Text = $Text
    Save-RunnerStatus
    if ($null -ne $Script:JobLog) { $Script:JobLog.WriteLine($Text); $Script:JobLog.Flush() }
    else { Write-Host $Text -ForegroundColor Cyan }
}

function Invoke-RunnerEntraPost([string] $Url, [hashtable] $Body) {
    # Returns @{ Ok; Data } where Data is the JSON reply, also for an OAuth error reply (HTTP 400).
    try {
        return @{ Ok = $true; Data = (Invoke-RestMethod -Method Post -Uri $Url -Body $Body -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing -TimeoutSec 60) }
    } catch {
        $txt = ''
        if ($null -ne $_.ErrorDetails -and $_.ErrorDetails.Message) { $txt = $_.ErrorDetails.Message }
        elseif ($null -ne $_.Exception.Response) {
            try { $txt = (New-Object IO.StreamReader($_.Exception.Response.GetResponseStream())).ReadToEnd() } catch { }
        }
        $data = $null
        if ($txt -ne '') { try { $data = $txt | ConvertFrom-Json } catch { } }
        if ($null -eq $data) { $data = [pscustomobject]@{ error = 'no_reply'; error_description = $_.Exception.Message } }
        return @{ Ok = $false; Data = $data }
    }
}

function Get-RunnerEntraError($Data) {
    # The first line of Microsoft's error text (it carries an AADSTS code, never a token).
    $d = [string]$Data.error_description
    if ($d -eq '') { $d = [string]$Data.error }
    return ($d -split "`r?`n")[0]
}

function Get-RunnerEntraToken($Opt) {
    $tenant = [string]$Opt.EntraTenant
    if ($tenant -eq '') { $tenant = 'organizations' }
    $clientId = [string]$Opt.EntraClientId
    if ($clientId -eq '') { $clientId = $Script:EntraDefaultClientId }
    if ($Script:EntraFailed.ContainsKey($tenant)) { throw $Script:EntraFailed[$tenant] }
    $now = [DateTime]::UtcNow
    $t = $Script:EntraTokens[$tenant]
    if ($null -ne $t -and $t.Expires -gt $now.AddMinutes(5)) { return $t.Access }
    # Windows PowerShell 5.1 may still default to TLS 1.0, which Microsoft's sign-in service refuses.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $base = 'https://login.microsoftonline.com/' + [Uri]::EscapeDataString($tenant) + '/oauth2/v2.0/'
    if ($null -ne $t -and $t.Refresh) {
        $r = Invoke-RunnerEntraPost ($base + 'token') @{ grant_type = 'refresh_token'; client_id = $clientId; refresh_token = $t.Refresh; scope = $Script:EntraScope }
        if ($r.Ok -and $r.Data.access_token) {
            $Script:EntraTokens[$tenant] = @{ Access = [string]$r.Data.access_token; Refresh = [string]$r.Data.refresh_token; Expires = $now.AddSeconds([int]$r.Data.expires_in) }
            Write-RunLog 'Entra ID: the sign-in was renewed in memory (no new code needed).'
            return $Script:EntraTokens[$tenant].Access
        }
    }
    $help = ' The sign-in talks only to Microsoft''s sign-in service; if your organisation blocks it (Conditional Access), run the .sql files in SSMS instead: see RUN-IN-SSMS.txt.'
    $r = Invoke-RunnerEntraPost ($base + 'devicecode') @{ client_id = $clientId; scope = $Script:EntraScope }
    if (-not $r.Ok -or -not $r.Data.device_code) {
        $Script:EntraFailed[$tenant] = 'Entra ID sign-in could not start: ' + (Get-RunnerEntraError $r.Data) + '.' + $help
        throw $Script:EntraFailed[$tenant]
    }
    $dc = $r.Data
    $url = [string]$dc.verification_uri
    Write-RunLog ('Entra ID: waiting for you to sign in at ' + $url + ' (the code is shown on screen, not logged).')
    Write-RunnerScreen ('SIGN IN: open ' + $url + ' in a browser and enter the code ' + [string]$dc.user_code + ' (sign in with your MFA there; the code expires in ' + [int]([int]$dc.expires_in / 60) + ' minutes).')
    $interval = [Math]::Max(1, [int]$dc.interval)
    $deadline = $now.AddSeconds([int]$dc.expires_in)
    while ([DateTime]::UtcNow -lt $deadline) {
        for ($i = 0; $i -lt $interval * 4; $i++) {
            if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
            Start-Sleep -Milliseconds 250
        }
        $p = Invoke-RunnerEntraPost ($base + 'token') @{ grant_type = 'urn:ietf:params:oauth:grant-type:device_code'; client_id = $clientId; device_code = [string]$dc.device_code }
        if ($p.Ok -and $p.Data.access_token) {
            $Script:EntraTokens[$tenant] = @{ Access = [string]$p.Data.access_token; Refresh = [string]$p.Data.refresh_token; Expires = [DateTime]::UtcNow.AddSeconds([int]$p.Data.expires_in) }
            Write-RunLog 'Entra ID: signed in. The token is held in memory only.' 'OK'
            Write-RunnerScreen 'Signed in with Entra ID. Connecting...'
            return $Script:EntraTokens[$tenant].Access
        }
        $err = [string]$p.Data.error
        if ($err -eq 'authorization_pending') { continue }
        if ($err -eq 'slow_down') { $interval += 5; continue }
        $Script:EntraFailed[$tenant] = 'Entra ID sign-in failed: ' + (Get-RunnerEntraError $p.Data) + '.' + $help
        throw $Script:EntraFailed[$tenant]
    }
    $Script:EntraFailed[$tenant] = 'Entra ID sign-in failed: the code expired before the sign-in finished.' + $help
    throw $Script:EntraFailed[$tenant]
}

function Test-RunnerEntraJoined {
    # This computer is joined to Microsoft Entra ID (then "Active Directory Integrated" can sign in with no code).
    try { return (@(Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CloudDomainJoin\JoinInfo' -ErrorAction Stop).Count -gt 0) } catch { return $false }
}

function New-RunnerConnection([string] $Server, $Opt) {
    if ($Opt.Entra -eq 'Mfa') {
        # An Entra-joined computer first tries "Active Directory Integrated" (no code); if that cannot sign in, the code.
        if ($null -eq $Script:EntraIntegratedOk -and (Test-RunnerEntraJoined)) {
            try {
                $c = New-RunnerConnectionCore $Server $Opt 'Integrated'
                $Script:EntraIntegratedOk = $true
                Write-RunLog ('[' + $Server + '] Entra ID: signed in with this computer''s Windows sign-in (Active Directory Integrated).')
                return $c
            } catch {
                $Script:EntraIntegratedOk = $false
                Write-RunLog ('[' + $Server + '] Entra ID: Active Directory Integrated did not sign in (' + (($_.Exception.Message -split "`r?`n")[0]) + '); using a sign-in code instead.') 'WARN'
            }
        }
        if ($Script:EntraIntegratedOk -eq $true) { return (New-RunnerConnectionCore $Server $Opt 'Integrated') }
        return (New-RunnerConnectionCore $Server $Opt 'Token')
    }
    return (New-RunnerConnectionCore $Server $Opt '')
}

function New-RunnerConnectionCore([string] $Server, $Opt, [string] $EntraMode) {
    $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $b['Data Source'] = $Server
    $b['Initial Catalog'] = 'master'
    $b['Application Name'] = 'SQLDBA.ORG sp_triage runner'
    $b['Connect Timeout'] = [int]$Opt.ConnectTimeout
    $b['Encrypt'] = [bool]$Opt.Encrypt
    $b['TrustServerCertificate'] = [bool]$Opt.TrustServerCertificate
    $b['Pooling'] = $false
    if ($EntraMode -eq 'Integrated') {
        $b['Integrated Security'] = $false
        $b['Authentication'] = 'Active Directory Integrated'
        $conn = New-Object System.Data.SqlClient.SqlConnection($b.ConnectionString)
    } elseif ($EntraMode -eq 'Token') {
        $b['Integrated Security'] = $false
        $conn = New-Object System.Data.SqlClient.SqlConnection($b.ConnectionString)
        $conn.AccessToken = Get-RunnerEntraToken $Opt
    } elseif ($null -ne $Opt.Credential) {
        $b['Integrated Security'] = $false
        $pw = $Opt.Credential.Password.Copy()
        $pw.MakeReadOnly()
        $cred = New-Object System.Data.SqlClient.SqlCredential($Opt.Credential.UserName, $pw)
        $conn = New-Object System.Data.SqlClient.SqlConnection($b.ConnectionString, $cred)
    } else {
        $b['Integrated Security'] = $true
        $conn = New-Object System.Data.SqlClient.SqlConnection($b.ConnectionString)
    }
    $Script:InfoMessages = New-Object System.Collections.Generic.List[string]
    $conn.add_InfoMessage({
        param($s, $e)
        if ($null -ne $Script:InfoMessages) { $Script:InfoMessages.Add($e.Message) }
        # With FireInfoMessageEventOnUserErrors on (only while a script's results are read), an error of severity 11-16
        # arrives here instead of stopping the read: record it, keep the result sets.
        if ($null -ne $Script:UserErrors) { foreach ($er in $e.Errors) { if ($er.Class -ge 11) { $Script:UserErrors.Add(('Msg ' + $er.Number + ', Level ' + $er.Class + ', line ' + $er.LineNumber + ': ' + $er.Message)) } } }
    })
    $conn.Open()
    # The SQLTriage app's session settings for its diagnostic runs: read uncommitted, give up on
    # a lock after 5 s, ANSI_WARNINGS on.
    $c = $conn.CreateCommand()
    try { $c.CommandText = 'SET ANSI_WARNINGS ON;SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;SET LOCK_TIMEOUT 5000;'; [void]$c.ExecuteNonQuery() } finally { $c.Dispose() }
    return $conn
}

function Invoke-RunnerSql($Conn, [string] $Sql, [int] $Timeout = 120, [hashtable] $Params = @{}, [switch] $NoResults) {
    $cmd = $Conn.CreateCommand()
    $cmd.CommandText = $Sql
    $cmd.CommandTimeout = $Timeout
    foreach ($k in $Params.Keys) {
        $p = $cmd.Parameters.Add($k, [System.Data.SqlDbType]::NVarChar, 4000)
        $p.Value = [string]$Params[$k]
    }
    try {
        if ($NoResults) { [void]$cmd.ExecuteNonQuery(); return $null }
        $da = New-Object System.Data.SqlClient.SqlDataAdapter($cmd)
        $ds = New-Object System.Data.DataSet
        $ds.Locale = [Globalization.CultureInfo]::InvariantCulture
        [void]$da.Fill($ds)
        return , $ds
    } finally { $cmd.Dispose() }
}

function Get-RunnerObjectState($Conn, $Obj) {
    # $null when the object is missing; else its dates (no dates for a schema). Names go in as parameters; the
    # database name only picks which database's sp_executesql runs the query.
    if ($Obj.Kind -eq 'Schema') { $q = 'SELECT CAST(NULL AS datetime) AS create_date, CAST(NULL AS datetime) AS modify_date FROM sys.schemas WHERE name = @n AND @s = @s' }
    else { $q = 'SELECT o.create_date, o.modify_date FROM sys.objects AS o JOIN sys.schemas AS s ON s.schema_id = o.schema_id WHERE o.name = @n AND s.name = @s' }
    $sql = "IF DB_ID(@db) IS NOT NULL BEGIN DECLARE @x nvarchar(400) = QUOTENAME(@db) + N'.sys.sp_executesql'; EXEC @x @q, N'@n sysname, @s sysname', @n = @n, @s = @s; END"
    $ds = Invoke-RunnerSql $Conn $sql 60 @{ '@db' = $Obj.Db; '@n' = (ConvertFrom-RunnerToken $Obj.Name); '@s' = $Obj.Schema; '@q' = $q }
    if ($ds.Tables.Count -eq 0 -or $ds.Tables[0].Rows.Count -eq 0) { return $null }
    $r = $ds.Tables[0].Rows[0]
    if ($r.modify_date -is [DBNull]) { return @{ Created = $null; Modified = $null } }
    return @{ Created = [datetime]$r.create_date; Modified = [datetime]$r.modify_date }
}

function Get-RunnerProcBatch($Item) {
    # The install batch that creates or alters the procedure (the last such batch of the script), for the target.
    if ($null -eq $Item.Batches) { $Item.Batches = Split-SqlBatches (Get-RunnerInstallText $Item) }
    $lead = '^(?is)(\s*(/\*.*?\*/|--[^\n]*\n))*\s*(CREATE|ALTER)\s+PROC'
    $hit = $null
    foreach ($bt in $Item.Batches) { if ($bt -match $lead) { $hit = $bt } }
    return $hit
}

function ConvertTo-RunnerDefinitionKey([string] $Text) {
    # A module definition as SQL Server stores it, compared without line-ending differences, outer white space, or
    # whether it was written CREATE or ALTER.
    $t = ($Text -replace "`r`n", "`n").Trim()
    return [regex]::Replace($t, '^(?is)((\s*(/\*.*?\*/|--[^\n]*\n))*\s*)(CREATE|ALTER)\b', '${1}X')
}

function Get-RunnerProcVersion([string] $Text) {
    # The version a procedure states about itself: @Version = '8.34', @VersionDate = '20260702' (First Responder Kit,
    # sp_triage) or @version = N'2.8' and @version_date = '...' (Darling Data). Empty when it states none.
    $v = ''; $d = ''
    if ([string]::IsNullOrEmpty($Text)) { return @{ Version = ''; Date = '' } }
    $m = [regex]::Match($Text, "(?i)@version\s*=\s*N?'([0-9][^']{0,30})'")
    if ($m.Success) { $v = $m.Groups[1].Value }
    $m = [regex]::Match($Text, "(?i)@version_?date\s*=\s*N?'(\d{4})-?(\d{2})-?(\d{2})")
    if ($m.Success) { $d = $m.Groups[1].Value + $m.Groups[2].Value + $m.Groups[3].Value }
    return @{ Version = $v; Date = $d }
}

function Get-RunnerVersionText($V) {
    if ($V.Version -eq '' -and $V.Date -eq '') { return 'no version stated' }
    $t = $V.Version
    if ($V.Date -ne '') { $t = ($t + ' ' + $V.Date.Substring(0, 4) + '-' + $V.Date.Substring(4, 2) + '-' + $V.Date.Substring(6, 2)).Trim() }
    return $t
}

function Compare-RunnerVersion($A, $B) {
    # -1 when A is older than B, 0 equal, 1 newer; $null when they cannot be compared. The date wins when both have one.
    if ($A.Date -ne '' -and $B.Date -ne '') { return [Math]::Sign([string]::CompareOrdinal($A.Date, $B.Date)) }
    $va = $null; $vb = $null
    if ([version]::TryParse(($A.Version -replace '[^0-9.].*$', ''), [ref]$va) -and [version]::TryParse(($B.Version -replace '[^0-9.].*$', ''), [ref]$vb)) { return $va.CompareTo($vb) }
    return $null
}

function Get-RunnerProcCompare($Conn, $Item, $Obj) {
    # How the procedure on the server compares with the bundled copy (for this target). Read only. State:
    # 'Same' exactly the bundled copy; 'Newer' a newer version than the bundled one; 'Older' an older version, or the
    # same version changed, or no comparable version; 'Unreadable' this login cannot read its definition.
    $batch = Get-RunnerProcBatch $Item
    $bv = Get-RunnerProcVersion $batch
    $res = @{ State = 'Older'; Server = @{ Version = ''; Date = '' }; Bundled = $bv; Text = ''; Order = $null }
    $sql = "IF DB_ID(@db) IS NOT NULL BEGIN DECLARE @x nvarchar(400) = QUOTENAME(@db) + N'.sys.sp_executesql'; EXEC @x N'SELECT m.definition FROM sys.sql_modules AS m JOIN sys.objects AS o ON o.object_id = m.object_id JOIN sys.schemas AS s ON s.schema_id = o.schema_id WHERE o.name = @n AND s.name = @s', N'@n sysname, @s sysname', @n = @n, @s = @s; END"
    $ds = Invoke-RunnerSql $Conn $sql 60 @{ '@db' = $Obj.Db; '@n' = (ConvertFrom-RunnerToken $Obj.Name); '@s' = $Obj.Schema }
    if ($ds.Tables.Count -eq 0 -or $ds.Tables[0].Rows.Count -eq 0 -or $ds.Tables[0].Rows[0][0] -is [DBNull]) {
        $res.State = 'Unreadable'
        $res.Text = 'its definition cannot be read by this login (VIEW DEFINITION), so its version is unknown'
        return $res
    }
    $def = [string]$ds.Tables[0].Rows[0][0]
    $res.Server = Get-RunnerProcVersion $def
    $pair = 'version ' + (Get-RunnerVersionText $res.Server) + '; bundled ' + (Get-RunnerVersionText $bv)
    if ($null -ne $batch -and (ConvertTo-RunnerDefinitionKey $def) -ceq (ConvertTo-RunnerDefinitionKey $batch)) {
        $res.State = 'Same'; $res.Text = 'the same as the bundled copy (' + (Get-RunnerVersionText $bv) + ')'
        return $res
    }
    $cmp = Compare-RunnerVersion $res.Server $bv
    $res.Order = $cmp
    if ($cmp -eq 1) { $res.State = 'Newer'; $res.Text = 'NEWER than the bundled copy (' + $pair + ')' }
    elseif ($cmp -eq 0) { $res.Text = 'the same version as the bundled copy, but changed (' + $pair + ')' }
    elseif ($cmp -eq -1) { $res.Text = 'OLDER than the bundled copy (' + $pair + ')' }
    else { $res.Text = 'different from the bundled copy (' + $pair + ')' }
    return $res
}

function Test-RunnerBundledCopy($Conn, $Item, $Obj) {
    # 'Same' when the procedure on the server is exactly the bundled one, 'Different' when it is not, 'Unreadable'
    # when this login cannot read its definition (no VIEW DEFINITION). Read only.
    $c = Get-RunnerProcCompare $Conn $Item $Obj
    if ($c.State -eq 'Same' -or $c.State -eq 'Unreadable') { return $c.State }
    return 'Different'
}

function Get-RunnerConfig($Conn) {
    $ds = Invoke-RunnerSql $Conn 'SELECT name, CONVERT(bigint, value) AS value, CONVERT(bigint, value_in_use) AS value_in_use, CONVERT(int, is_advanced) AS is_advanced FROM sys.configurations ORDER BY name;' 60
    $h = @{}
    foreach ($r in $ds.Tables[0].Rows) { $h[[string]$r.name] = @{ Value = [long]$r.value; InUse = [long]$r.value_in_use; Advanced = ([int]$r.is_advanced -eq 1) } }
    return $h
}

function Restore-RunnerConfig($Conn, [hashtable] $Before, [string] $Server) {
    # Puts back every sys.configurations value that differs from the record taken before the run.
    $after = Get-RunnerConfig $Conn
    $changed = @($Before.Keys | Where-Object { $after.ContainsKey($_) -and ($after[$_].Value -ne $Before[$_].Value) } | Sort-Object)
    $inUseOnly = @($Before.Keys | Where-Object { $after.ContainsKey($_) -and ($after[$_].Value -eq $Before[$_].Value) -and ($after[$_].InUse -ne $Before[$_].InUse) } | Sort-Object)
    foreach ($n in $inUseOnly) {
        Write-RunLog ("[$Server] Setting '$n': value in use moved from " + $Before[$n].InUse + ' to ' + $after[$n].InUse + ' (the configured value was already ' + $Before[$n].Value + ' before the run; a RECONFIGURE applied it).') 'WARN'
    }
    if ($changed.Count -eq 0) {
        Write-RunLog "[$Server] Server settings: no setting differs from the record taken before the run."
        return @()
    }
    $sao = 'show advanced options'
    $lines = New-Object System.Collections.Generic.List[string]
    $needAdvanced = @($changed | Where-Object { $_ -ne $sao -and $Before[$_].Advanced }).Count -gt 0
    if ($needAdvanced -and $after.ContainsKey($sao) -and $after[$sao].Value -ne 1) { $lines.Add("EXEC sys.sp_configure N'show advanced options', 1; RECONFIGURE WITH OVERRIDE;") }
    foreach ($n in $changed) {
        if ($n -eq $sao) { continue }
        Write-RunLog ("[$Server] Setting '$n' was changed by the run: " + $Before[$n].Value + ' -> ' + $after[$n].Value + '. Putting it back to ' + $Before[$n].Value + '.') 'WARN'
        $lines.Add('EXEC sys.sp_configure N''' + $n.Replace("'", "''") + ''', ' + $Before[$n].Value + ';')
    }
    $lines.Add('RECONFIGURE WITH OVERRIDE;')
    if ($after.ContainsKey($sao) -and ($needAdvanced -or $changed -contains $sao)) {
        if ($changed -contains $sao) { Write-RunLog ("[$Server] Setting 'show advanced options' was changed by the run: " + $Before[$sao].Value + ' -> ' + $after[$sao].Value + '. Putting it back.') 'WARN' }
        $lines.Add("EXEC sys.sp_configure N'show advanced options', " + $Before[$sao].Value + '; RECONFIGURE WITH OVERRIDE;')
    }
    [void](Invoke-RunnerSql $Conn ($lines -join "`r`n") 120 -NoResults)
    $check = Get-RunnerConfig $Conn
    $still = @($changed | Where-Object { $check[$_].Value -ne $Before[$_].Value })
    if ($still.Count -gt 0) {
        Write-RunLog ("[$Server] Could NOT put back: " + ($still -join ', ') + '. Check these settings by hand.') 'ERROR'
        $Script:SettingsNotPutBack.Add(($Server + ': ' + ($still -join ', ')))
    }
    else { Write-RunLog ("[$Server] Server settings put back: " + ($changed -join ', ') + '. Checked: they now match the record taken before the run.') 'OK' }
    return $changed
}

function Compare-RunnerConfig($Conn, [hashtable] $Before, [string] $Server) {
    # Read-only runs: compare the settings with the record taken before the run, and only report. Never writes.
    $after = Get-RunnerConfig $Conn
    $diff = @($Before.Keys | Where-Object { $after.ContainsKey($_) -and ($after[$_].Value -ne $Before[$_].Value -or $after[$_].InUse -ne $Before[$_].InUse) } | Sort-Object)
    if ($diff.Count -eq 0) { Write-RunLog "[$Server] Server settings: none differs from the record taken before the run (read-only run: compared, not changed)." 'OK'; return }
    foreach ($n in $diff) { Write-RunLog ("[$Server] Setting '$n' differs from the record taken before the run: " + $Before[$n].Value + ' -> ' + $after[$n].Value + '. The read-only run changes no setting; someone or something else did. Left as it is.') 'WARN' }
}

function Get-RunnerSelection([string[]] $Ids) {
    # The bundle items to run, in run order, with the procedures they need added.
    $want = @{}
    if ($null -eq $Ids -or $Ids.Count -eq 0) { foreach ($b in $Bundle) { if ($b.Default) { $want[$b.Id] = $true } } }
    else {
        # -Scripts 'a,b' arrives as ONE string through powershell.exe -File, so split it; 'sp_triage' finds 'SQLDBA.ORG.sp_triage'.
        foreach ($i in @($Ids | ForEach-Object { $_ -split '[,;\s]+' } | Where-Object { $_ -ne '' })) {
            $m = @($Bundle | Where-Object { $_.Id -ieq $i.Trim() })
            if ($m.Count -eq 0) { $m = @($Bundle | Where-Object { $_.Id.EndsWith('.' + $i.Trim(), [StringComparison]::OrdinalIgnoreCase) }) }
            if ($m.Count -eq 0) { throw ("Unknown script id '" + $i + "'. Known ids: " + (($Bundle | ForEach-Object { $_.Id }) -join ', ')) }
            $want[$m[0].Id] = $true
        }
    }
    $added = $true
    while ($added) {
        $added = $false
        foreach ($b in $Bundle) { if ($want.ContainsKey($b.Id)) { foreach ($r in $b.Requires) { if (-not $want.ContainsKey($r)) { $want[$r] = $true; $added = $true } } } }
    }
    return @($Bundle | Where-Object { $want.ContainsKey($_.Id) } | Sort-Object { $_.Order })
}

$DocEngineNames = @{ 1 = 'Personal or Desktop'; 2 = 'Standard'; 3 = 'Enterprise'; 4 = 'Express'; 5 = 'Azure SQL Database'; 6 = 'Azure Synapse'; 8 = 'Azure SQL Managed Instance'; 9 = 'Azure SQL Edge'; 11 = 'Azure Synapse serverless' }

function Get-RunnerEngineName([int] $Edition) {
    if ($DocEngineNames.ContainsKey($Edition)) { return ($DocEngineNames[$Edition] + ' (engine edition ' + $Edition + ')') }
    return ('engine edition ' + $Edition)
}

function Get-RunnerLatest($Conn, $Obj, [string] $Column) {
    # @{ Text; Rows; Object } for a results table that exists: its newest value of $Column and its row count. $null when
    # the table is missing or cannot be read. Read only.
    if ($null -eq (Get-RunnerObjectState $Conn $Obj)) { return $null }
    $two = (Get-QuotedName $Obj.Schema) + '.' + (Get-QuotedName (ConvertFrom-RunnerToken $Obj.Name))
    $inner = 'SELECT CONVERT(nvarchar(40), MAX(' + (Get-QuotedName $Column) + '), 120) AS latest, COUNT_BIG(*) AS n FROM ' + $two + ';'
    try {
        $ds = Invoke-RunnerSql $Conn "DECLARE @x nvarchar(400) = QUOTENAME(@db) + N'.sys.sp_executesql'; EXEC @x @q;" 60 @{ '@db' = $Obj.Db; '@q' = $inner }
        $r = $ds.Tables[0].Rows[0]
        $txt = $(if ($r.latest -is [DBNull]) { '(no date)' } else { [string]$r.latest })
        return @{ Text = $txt; Rows = [long]$r.n; Object = (Get-ObjectDisplayName $Obj) }
    } catch { return $null }
}

function Get-ServerPlan($Conn, $Items, $Opt, [int] $EngineEdition = 0) {
    # One row per object the selected scripts install or write: what the run will do with it. Read only.
    $rows = New-Object System.Collections.Generic.List[object]
    if ($Opt.ReadOnly) {
        foreach ($b in $Items) {
            if ($b.Id -eq 'corpus_checks') { $text = 'read only: ' + @(Get-RunnerCorpus).Count + ' corpus checks, one plain query each (session #temp tables and table variables only); creates nothing' }
            else { $text = 'read-only query: creates nothing' }
            $rows.Add(@{ Script = $b.Id; Kind = 'Query'; Object = '(none)'; Action = 'Query'; Text = $text; Obj = $null; Existed = $false })
        }
        $rows.Add(@{ Script = '(server)'; Kind = 'Settings'; Object = 'sys.configurations'; Action = 'Note'; Text = 'read before and after the run and compared; never changed'; Obj = $null; Existed = $false })
        return , $rows
    }
    # The target database: it must exist, be online and writable. The runner never creates a database.
    $tgtWhy = ''
    $installs = @($Items | Where-Object { $_.Install -and -not (@($_.SkipOnEngineEdition) -contains $EngineEdition) })
    if ($Script:Target.Active -and $installs.Count -gt 0) {
        $tq = "SELECT DB_ID(@db) AS id, (SELECT state_desc FROM sys.databases WHERE name = @db) AS state_desc, CONVERT(nvarchar(30), DATABASEPROPERTYEX(@db, 'Updateability')) AS upd, HAS_PERMS_BY_NAME(@db, 'DATABASE', 'CREATE PROCEDURE') AS cp, HAS_PERMS_BY_NAME(@db, 'DATABASE', 'CREATE TABLE') AS ct;"
        $tr = (Invoke-RunnerSql $Conn $tq 60 @{ '@db' = $Script:Target.Db }).Tables[0].Rows[0]
        if ($tr.id -is [DBNull]) { $tgtWhy = 'the target database ' + $Script:Target.Db + ' does not exist on this server (the runner never creates databases)' }
        elseif ([string]$tr.state_desc -ne 'ONLINE') { $tgtWhy = 'the target database ' + $Script:Target.Db + ' is ' + [string]$tr.state_desc + ', not ONLINE' }
        elseif ([string]$tr.upd -ne 'READ_WRITE') { $tgtWhy = 'the target database ' + $Script:Target.Db + ' is ' + [string]$tr.upd + ' (a read-only database or a readable secondary)' }
        else {
            $tt = 'Target: ' + $Script:Target.Db + '.' + $Script:Target.Schema + $(if ($Script:Target.Tag -ne '') { ', names tagged ' + $Script:Target.Tag + ' for this run' } else { '' })
            if ([string]$tr.cp -ne '1' -or [string]$tr.ct -ne '1') { $tt += '. This login may lack CREATE PROCEDURE or CREATE TABLE there (HAS_PERMS_BY_NAME); the install reports it if so' }
            $rows.Add(@{ Script = '(target)'; Kind = 'Database'; Object = $Script:Target.Db; Action = 'Note'; Text = $tt; Obj = $null; Existed = $true })
            if ($null -ne $Script:Target.SchemaObj) {
                $ss = Get-RunnerObjectState $Conn $Script:Target.SchemaObj
                if ($null -eq $ss) {
                    $text = 'missing: will be CREATED (CREATE SCHEMA)'
                    if ($Opt.RemoveAfter) { $text += '; removed after the run when empty' }
                    $rows.Add(@{ Script = '(target)'; Kind = 'Schema'; Object = (Get-ObjectDisplayName $Script:Target.SchemaObj); Action = 'Create'; Text = $text; Obj = $Script:Target.SchemaObj; Existed = $false; Install = $true; IsTargetSchema = $true })
                } else {
                    $rows.Add(@{ Script = '(target)'; Kind = 'Schema'; Object = (Get-ObjectDisplayName $Script:Target.SchemaObj); Action = 'Keep'; Text = 'exists: used as it is'; Obj = $Script:Target.SchemaObj; Existed = $true })
                }
            }
        }
    }
    foreach ($b in $Items) {
        if (@($b.SkipOnEngineEdition) -contains $EngineEdition) {
            $rows.Add(@{ Script = $b.Id; Kind = 'Platform'; Object = '(none)'; Action = 'NotApplicable'; Text = ('not applicable on ' + (Get-RunnerEngineName $EngineEdition) + ': will NOT run here, nothing installed'); Obj = $null; Existed = $false })
            continue
        }
        if ($tgtWhy -ne '' -and $b.Install) {
            $rows.Add(@{ Script = $b.Id; Kind = 'Target'; Object = $Script:Target.Db; Action = 'Skip'; Text = ($tgtWhy + ': ' + $b.Id + ' will NOT run here, nothing installed'); Obj = $null; Existed = $false })
            continue
        }
        # The newest results already in this script's results table (date and rows), shown in the plan; with "Use latest
        # results" a table that has rows is read as it is and the script is not re-run.
        $latest = @{}
        if (-not [string]::IsNullOrEmpty($b.LatestColumn)) {
            foreach ($tw in @($b.Writes | Where-Object { $_.Kind -eq 'Table' })) { $lt = Get-RunnerLatest $Conn $tw $b.LatestColumn; if ($null -ne $lt) { $latest[(Get-ObjectDisplayName $tw)] = $lt } }
        }
        $first = @($latest.Values | Where-Object { $_.Rows -gt 0 } | Select-Object -First 1)
        if ($Opt.UseLatest -and $first.Count -gt 0) {
            if ($Opt.Anonymise -and -not [string]::IsNullOrEmpty($b.AnonExec)) {
                $rows.Add(@{ Script = $b.Id; Kind = 'Results'; Object = $first[0].Object; Action = 'Note'; Text = ('results from ' + $first[0].Text + ' are on the server, but with Anonymise names on ' + $b.Id + ' runs again (the stored rows are not anonymised)'); Obj = $null; Existed = $true })
            } else {
                $rows.Add(@{ Script = $b.Id; Kind = 'Results'; Object = $first[0].Object; Action = 'Reuse'; Text = ('latest results already on the server, from ' + $first[0].Text + ' (' + $first[0].Rows + ' rows in the table): read as they are; ' + $b.Id + ' is NOT re-run and nothing is installed'); Obj = $null; Existed = $true })
                continue
            }
        }
        foreach ($o in $b.Objects) {
            $st = Get-RunnerObjectState $Conn $o
            $when = ''
            if ($null -ne $st -and $null -ne $st.Modified) { $when = ' (last changed ' + $st.Modified.ToString('yyyy-MM-dd') + ')' }
            $cmp = $null
            if ($null -ne $st -and -not $Opt.UpdateExisting) { $cmp = Get-RunnerProcCompare $Conn $b $o }
            $anonNeedsCopy = $Opt.Anonymise -and -not [string]::IsNullOrEmpty($b.AnonExec)
            $adv = ''
            if ($null -eq $st) { $act = 'Create'; $text = 'missing: will be CREATED' }
            elseif ($Opt.UpdateExisting) { $act = 'Replace'; $text = 'exists' + $when + ': will be REPLACED with the bundled version' }
            elseif ($cmp.State -eq 'Older' -and $Opt.UpdateOutdated) { $act = 'Replace'; $text = 'exists' + $when + ', ' + $cmp.Text + ': will be REPLACED with the bundled version' }
            elseif ($anonNeedsCopy -and $cmp.State -ne 'Same') {
                # Anonymise names is trusted only with the bundled copy: an older copy may lack @Anonymise or hide less.
                $act = 'Skip'
                if ($cmp.State -eq 'Unreadable') { $text = 'exists' + $when + ', but this login cannot read its definition (VIEW DEFINITION), so the runner cannot confirm it is the bundled copy: with Anonymise names on, ' + $b.Id + ' will NOT run here' }
                else { $text = 'exists' + $when + ', ' + $cmp.Text + ': with Anonymise names on, ' + $b.Id + ' will NOT run here (update it, or use Pack to run the bundled copy beside it)' }
            }
            elseif ($cmp.State -eq 'Older') {
                if ($b.RecommendUpdate -and $cmp.Order -eq -1) {
                    # Updating stays opt-in; an older version stamp gets a recommendation (Adrian 2026-12-19).
                    $adv = 'This server has version ' + (Get-RunnerVersionText $cmp.Server) + '; this runner carries ' + (Get-RunnerVersionText $cmp.Bundled) + '.'
                    if (-not [string]::IsNullOrEmpty($b.ChangeNote)) { $adv += ' What changed: ' + $b.ChangeNote }
                }
                $act = 'Outdated'; $text = 'exists' + $when + ', ' + $cmp.Text + ': AN UPDATE IS AVAILABLE. Left in place this run and the existing copy runs (update it with "Update procedures that differ", or use Pack to run the bundled copy beside it)' }
            else { $act = 'Keep'; $text = 'exists' + $when + ', ' + $cmp.Text + ': left in place, not changed' }
            if ($Opt.RemoveAfter -and $act -eq 'Create') { $text += '; removed after the run' }
            $rows.Add(@{ Script = $b.Id; Kind = $o.Kind; Object = (Get-ObjectDisplayName $o); Action = $act; Text = $text; Obj = $o; Existed = ($null -ne $st); Install = $true; Advice = $adv })
        }
        foreach ($t in $b.Writes) {
            $st = Get-RunnerObjectState $Conn $t
            $lt = $latest[(Get-ObjectDisplayName $t)]
            if ($null -eq $st) { $act = 'Create'; $text = 'missing: the run creates it' }
            elseif ($null -ne $lt -and $lt.Rows -gt 0) { $act = 'Keep'; $text = 'exists, latest results from ' + $lt.Text + ' (' + $lt.Rows + ' rows): the run adds to it, does not replace it' }
            else { $act = 'Keep'; $text = 'exists: the run writes to it, does not replace it' }
            if ($t.Note) { $text += ' (' + $t.Note + ')' }
            if ($Opt.RemoveAfter -and $act -eq 'Create') { $text += '; removed after the run' }
            $rows.Add(@{ Script = $b.Id; Kind = $t.Kind; Object = (Get-ObjectDisplayName $t); Action = $act; Text = $text; Obj = $t; Existed = ($null -ne $st) })
        }
        if ($b.Note) { $rows.Add(@{ Script = $b.Id; Kind = 'Note'; Object = ''; Action = 'Note'; Text = $b.Note; Obj = $null; Existed = $false }) }
        if ($b.Objects.Count -eq 0 -and $b.Writes.Count -eq 0) {
            $rows.Add(@{ Script = $b.Id; Kind = 'Query'; Object = '(none)'; Action = 'Query'; Text = 'read-only query: creates nothing'; Obj = $null; Existed = $false })
        }
    }
    return , $rows
}

function Write-ServerPlan([string] $Server, $Plan) {
    Write-RunLog "[$Server] What will happen on this server:" 'PLAN'
    foreach ($r in $Plan) { Write-RunLog ("[$Server]   " + $r.Script + ' | ' + $r.Kind + ' ' + $r.Object + ' | ' + $r.Text) 'PLAN' }
    foreach ($r in @($Plan | Where-Object { -not [string]::IsNullOrEmpty($_.Advice) })) {
        Write-RunLog ("[$Server] RECOMMENDED: update " + $r.Object + ' (it is an older version). ' + $r.Advice + ' Updating replaces the procedure with the one in this runner; its results tables are kept. This run leaves the old one in place. To update, run again with -UpdateOutdated (in the window: Update in the update-recommended dialog, or tick "Update procedures that differ").') 'WARN'
    }
}

# "Anonymise names" in the files (2026-12-17: a client's CSV carried the server, typed as a public IP, in its ServerName
# column while sp_triage's own rows were tokens). With the option on, every file the run writes names each server by its
# label (Instance 1, 2, ...): the name as typed, its host part (no tcp: prefix, port or instance), and the name the server
# reports (@@SERVERNAME) and its machine part. Labels are kept in a key file BESIDE the run folder, never in it or its zip.
function Initialize-RunnerAnon($Servers, [bool] $On) {
    $Script:Anon = $null
    if (-not $On) { return }
    $Script:Anon = @{ Names = (New-Object System.Collections.Generic.List[object]); Label = @{}; Map = @{}; Regex = $null }
    $i = 0
    foreach ($s in @($Servers)) {
        if ($Script:Anon.Label.ContainsKey([string]$s)) { continue }
        $i++
        $label = $(if ($null -ne $Script:Report) { Get-ReportInstanceName $s } else { 'Instance ' + $i })
        $Script:Anon.Label[[string]$s] = $label
        Add-RunnerAnonName ([string]$s) $label 'typed'
    }
}

function Add-RunnerAnonName([string] $Name, [string] $Label, [string] $Kind) {
    if ($null -eq $Script:Anon -or [string]::IsNullOrWhiteSpace($Name)) { return }
    $n = $Name.Trim()
    $h = $n -replace '^(?i)(tcp|np|lpc|admin):', ''
    $p = ($h -split ',')[0].Trim()
    $m = ($p -split '\\')[0].Trim()
    $all = New-Object System.Collections.Generic.List[string]
    foreach ($f in @($n, $h, $p, $m)) { $all.Add($f); if ($f.Contains('\')) { $all.Add($f.Replace('\', '\\')) } }   # and as JSON writes it (manifest.json)
    foreach ($f in $all) {
        if ($f.Length -lt 3 -or @('localhost', '(local)', '(localdb)') -contains $f.ToLowerInvariant()) { continue }
        if ($Script:Anon.Map.ContainsKey($f.ToLowerInvariant())) { continue }
        $Script:Anon.Map[$f.ToLowerInvariant()] = $Label
        $Script:Anon.Names.Add(@{ Name = $f; Label = $Label; Kind = $Kind; Safe = (Get-SafeFileName $f) })
    }
    $alt = @($Script:Anon.Names | Sort-Object { $_.Name.Length } -Descending | ForEach-Object { [regex]::Escape($_.Name) }) -join '|'
    $Script:Anon.Regex = New-Object Text.RegularExpressions.Regex(('(?<![\w.-])(?:' + $alt + ')(?![\w-])'), 'IgnoreCase')
}

function Get-RunnerAnonLabel([string] $Server) {
    if ($null -eq $Script:Anon) { return $Server }
    if (-not $Script:Anon.Label.ContainsKey($Server)) { $Script:Anon.Label[$Server] = Get-ReportInstanceName $Server; Add-RunnerAnonName $Server $Script:Anon.Label[$Server] 'typed' }
    return $Script:Anon.Label[$Server]
}

function Protect-RunnerText([string] $Text) {
    # Every hidden server name in $Text becomes its label; unchanged when "Anonymise names" is off.
    if ($null -eq $Script:Anon -or $null -eq $Script:Anon.Regex -or [string]::IsNullOrEmpty($Text)) { return $Text }
    if (-not $Script:Anon.Regex.IsMatch($Text)) { return $Text }
    return $Script:Anon.Regex.Replace($Text, { param($x) $Script:Anon.Map[$x.Value.ToLowerInvariant()] })
}

function Get-RunnerFileServerName([string] $Server) {
    # The server part of a file name: the label without spaces (Instance1) when "Anonymise names" is on.
    if ($null -eq $Script:Anon) { return (Get-SafeFileName $Server) }
    return (Get-SafeFileName ((Get-RunnerAnonLabel $Server) -replace ' ', ''))
}

function Protect-RunnerRunDir([string] $RunDir) {
    # The backstop: every text file in the run folder (run.log is written masked) passes through Protect-RunnerText, and a
    # file whose NAME still holds a hidden name is reported (the file names are built from labels).
    if ($null -eq $Script:Anon) { return }
    $logPath = Join-Path $RunDir 'run.log'
    foreach ($f in @(Get-ChildItem -LiteralPath $RunDir -Recurse -File)) {
        if ($f.FullName -ieq $logPath) { continue }
        if (@('.csv', '.html', '.htm', '.md', '.txt', '.json', '.xml', '.sql') -contains $f.Extension.ToLowerInvariant()) {
            $bytes = [IO.File]::ReadAllBytes($f.FullName)
            $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            $off = $(if ($bom) { 3 } else { 0 })
            $text = (New-Object Text.UTF8Encoding($false)).GetString($bytes, $off, $bytes.Length - $off)
            $new = Protect-RunnerText $text
            if (-not [string]::Equals($new, $text, [StringComparison]::Ordinal)) { [IO.File]::WriteAllText($f.FullName, $new, (New-Object Text.UTF8Encoding($bom))) }
        }
        foreach ($e in $Script:Anon.Names) {
            if ($f.Name.IndexOf($e.Safe, [StringComparison]::OrdinalIgnoreCase) -ge 0) { Write-RunLog ('Anonymise names: the file name ' + (Protect-RunnerText $f.Name) + ' still holds a server name.') 'WARN'; break }
        }
    }
}

function Save-RunnerAnonKey([string] $RunDir) {
    # The key: label -> real name, BESIDE the run folder (<run folder>.names-key.csv), so neither the folder nor its zip holds it.
    if ($null -eq $Script:Anon) { return '' }
    $p = $RunDir.TrimEnd('\') + '.names-key.csv'
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('"Label","Name","Kind"')
    foreach ($e in @($Script:Anon.Names | Sort-Object { $_.Label }, { $_.Name })) { $lines.Add('"' + $e.Label + '","' + $e.Name.Replace('"', '""') + '","' + $e.Kind + '"') }
    [IO.File]::WriteAllText($p, (($lines -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($true)))
    return $p
}

function Get-SafeFileName([string] $Name) {
    # The app's SanitizeFileName: invalid file-name characters become _, at most 100 characters.
    if ([string]::IsNullOrWhiteSpace($Name)) { return 'unnamed' }
    $s = $Name
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $s = $s.Replace([string]$c, '_') }
    $s = $s.Replace('../', '_').Replace('..\', '_')
    if ($s.Length -gt 100) { $s = $s.Substring(0, 100) }
    return $s
}

function Get-FreePath([string] $Path) {
    # The app's NextFreeExportPath: "name (2).csv" ... on a clash.
    if (-not (Test-Path -LiteralPath $Path)) { return $Path }
    $dir = Split-Path -Parent $Path
    $stem = [IO.Path]::GetFileNameWithoutExtension($Path)
    $ext = [IO.Path]::GetExtension($Path)
    for ($n = 2; $n -le 99; $n++) { $c = Join-Path $dir ($stem + ' (' + $n + ')' + $ext); if (-not (Test-Path -LiteralPath $c)) { return $c } }
    return Join-Path $dir ($stem + '_' + (Get-Date -Format 'fffffff') + $ext)
}

function Write-AppCsv($Table, [string] $Path, [string] $PrependServer) {
    # The SQLTriage app's CSV: every header and value in double quotes, inner
    # quotes doubled in values, comma separated, CRLF after every line, UTF-8 with BOM. NULL is "". Values use
    # .ToString() in this computer's culture, as the app does. A "ServerName" column (the name as typed) goes
    # first unless the result already has one.
    $cols = @($Table.Columns | ForEach-Object { $_.ColumnName })
    $prep = (-not [string]::IsNullOrEmpty($PrependServer)) -and (@($cols | Where-Object { $_ -ieq 'ServerName' }).Count -eq 0)
    $w = New-Object IO.StreamWriter($Path, $false, (New-Object Text.UTF8Encoding($true)))
    try {
        $w.NewLine = "`r`n"
        $h = New-Object System.Collections.Generic.List[string]
        if ($prep) { $h.Add('"ServerName"') }
        foreach ($c in $cols) { $h.Add('"' + $c + '"') }
        $w.WriteLine(($h -join ','))
        $n = $cols.Count
        foreach ($r in $Table.Rows) {
            $v = New-Object System.Collections.Generic.List[string]
            if ($prep) { $v.Add('"' + (Protect-RunnerText $PrependServer).Replace('"', '""') + '"') }
            for ($i = 0; $i -lt $n; $i++) {
                $x = $r[$i]
                if ($null -eq $x -or $x -is [DBNull]) { $v.Add('""') } else { $v.Add('"' + (Protect-RunnerText $x.ToString()).Replace('"', '""') + '"') }
            }
            $w.WriteLine(($v -join ','))
        }
    } finally { $w.Dispose() }
}

function ConvertTo-RunnerLocalServerName([string] $Computer, [string] $Instance) {
    # The default instance is reached by the computer name; a named instance as COMPUTER\NAME.
    if ([string]::IsNullOrEmpty($Instance) -or $Instance -ieq 'MSSQLSERVER') { return $Computer }
    return $Computer + '\' + $Instance
}

function Get-RunnerLocalInstanceNames {
    # Instance names from HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL: the 64-bit view first (read
    # even from a 32-bit PowerShell), then the 32-bit view (a 32-bit instance on 64-bit Windows). Each name once.
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($view in @([Microsoft.Win32.RegistryView]::Registry64, [Microsoft.Win32.RegistryView]::Registry32)) {
        $base = $null; $key = $null
        try {
            $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $view)
            $key = $base.OpenSubKey('SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL')
            if ($null -ne $key) { foreach ($n in $key.GetValueNames()) { if ($n -ne '' -and -not ($names -contains $n)) { $names.Add($n) } } }
        } catch { }
        finally { if ($null -ne $key) { $key.Close() }; if ($null -ne $base) { $base.Close() } }
    }
    return , ([string[]]$names.ToArray())
}

function Get-RunnerLocalInstances([string[]] $Names = $null, [string] $Computer = $env:COMPUTERNAME, [scriptblock] $GetState = $null) {
    # Every SQL Server instance on this computer: @{ Instance; Server (the connect name); Service; State; Running }.
    # $Names and $GetState are for the offline test; a real run reads the registry and the service list.
    if ($null -eq $Names) { $Names = Get-RunnerLocalInstanceNames }   # no @(): that would wrap the array and turn it into one name
    if ($null -eq $GetState) { $GetState = { param($svc) $x = Get-Service -Name $svc -ErrorAction SilentlyContinue; if ($null -eq $x) { 'not found' } else { [string]$x.Status } } }
    $out = New-Object System.Collections.Generic.List[object]
    foreach ($n in @($Names)) {
        if ([string]::IsNullOrEmpty($n)) { continue }
        $svc = $(if ($n -ieq 'MSSQLSERVER') { 'MSSQLSERVER' } else { 'MSSQL$' + $n })
        $state = [string](& $GetState $svc)
        $out.Add(@{ Instance = $n; Server = (ConvertTo-RunnerLocalServerName $Computer $n); Service = $svc; State = $state; Running = ($state -eq 'Running') })
    }
    return , ([object[]]$out.ToArray())
}

function Add-RunnerLocalServers($Servers, $Found, $Skipped) {
    # Running instances join the server list (a name already there, in any case, is not added twice); the others go to
    # $Skipped. Returns the number added.
    $added = 0
    foreach ($f in @($Found)) {
        if (-not $f.Running) { if ($null -ne $Skipped) { $Skipped.Add($f) }; continue }
        if (-not ($Servers -contains $f.Server)) { $Servers.Add($f.Server); $added++ }
    }
    return $added
}

function Get-ServerListFromText([string[]] $Values) {
    $out = New-Object System.Collections.Generic.List[string]
    # -ServerList SQL01,1433 arrives as two items: a digits-only item is the port of the item typed just before it.
    $merged = New-Object System.Collections.Generic.List[string]
    foreach ($v in $Values) {
        if ($null -eq $v) { continue }
        if ($v.Trim() -match '^\d+$' -and $merged.Count -gt 0) { $merged[$merged.Count - 1] = $merged[$merged.Count - 1] + ',' + $v.Trim() }
        else { $merged.Add([string]$v) }
    }
    foreach ($v in $merged) {
        # Names are separated by new lines, ';' or ','. A comma followed by digits only is a port and stays with its
        # name: 'SQL01,1433' and 'tcp:SQL02\INST,50123' are one server each, as SSMS reads them.
        $parts = New-Object System.Collections.Generic.List[string]
        foreach ($p in ($v -split '[;\r\n]+')) {
            foreach ($q in ($p -split ',')) {
                $t = $q.Trim()
                if ($t -match '^\d+$' -and $parts.Count -gt 0 -and $parts[$parts.Count - 1] -ne '') { $parts[$parts.Count - 1] = $parts[$parts.Count - 1] + ',' + $t }
                else { $parts.Add($t) }
            }
            $parts.Add('')    # a port never joins a name from the entry before
        }
        foreach ($t in $parts) {
            if ($t -eq '' -or $t.StartsWith('#') -or $t.StartsWith('--')) { continue }
            if (-not ($out -contains $t)) { $out.Add($t) }
        }
    }
    return , $out
}

function Save-CleanupState([string] $Server, [hashtable] $ConfigBefore, $Created, $Opt) {
    # The window's "Stop now" kills the worker; this file lets a cleanup process put settings back
    # and (when asked) remove what this run created. Only server names, setting values and object names.
    if ([string]::IsNullOrEmpty($JobDir)) { return }
    $state = @{ Server = $Server; RemoveAfter = [bool]$Opt.RemoveAfter; Config = @{}; Created = @(); Planned = @(); RunDir = [string]$Script:CleanupRunDir }
    # Planned: every object the plan found MISSING. After a kill, the clean-up removes those that exist now (the same
    # rule as the end of a normal run), so a script stopped half way leaves nothing behind either.
    $state.Planned = @($Script:CleanupPlanned | ForEach-Object { @{ Db = $_.Db; Schema = $_.Schema; Name = $_.Name; Kind = $_.Kind } })
    foreach ($k in $ConfigBefore.Keys) { $state.Config[$k] = @{ Value = $ConfigBefore[$k].Value; InUse = $ConfigBefore[$k].InUse; Advanced = $ConfigBefore[$k].Advanced } }
    $state.Created = @($Created | ForEach-Object { @{ Db = $_.Db; Schema = $_.Schema; Name = $_.Name; Kind = $_.Kind } })
    $state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $JobDir $Script:CleanupStateName) -Encoding UTF8
}

function Remove-RunnerObjects($Conn, $Created, [string] $Server) {
    # Drops ONLY what this run created, newest first (view and table before schema, tables before procedures).
    $removed = New-Object System.Collections.Generic.List[string]
    # Pipe a List[object] to enumerate it: @($list) on a List[object] throws 'Argument types do not match' in
    # Windows PowerShell 5.1 (seen on 5.1.26100).
    $list = @($Created | ForEach-Object { $_ })
    [array]::Reverse($list)
    $rank = @{ View = 0; Table = 1; Procedure = 2; Schema = 3 }
    $list = @($list | Sort-Object { $rank[$_.Kind] })
    foreach ($o in $list) {
        $name = ConvertFrom-RunnerToken $o.Name
        $two = (Get-QuotedName $o.Schema) + '.' + (Get-QuotedName $name)
        switch ($o.Kind) {
            'Procedure' { $inner = 'IF OBJECT_ID(N''' + $two.Replace("'", "''") + ''', N''P'') IS NOT NULL DROP PROCEDURE ' + $two + ';' }
            'Table'     { $inner = 'IF OBJECT_ID(N''' + $two.Replace("'", "''") + ''', N''U'') IS NOT NULL DROP TABLE ' + $two + ';' }
            'View'      { $inner = 'IF OBJECT_ID(N''' + $two.Replace("'", "''") + ''', N''V'') IS NOT NULL DROP VIEW ' + $two + ';' }
            'Schema'    { $inner = 'IF SCHEMA_ID(N''' + $name.Replace("'", "''") + ''') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(N''' + $name.Replace("'", "''") + ''')) DROP SCHEMA ' + (Get-QuotedName $name) + ';' }
            default     { $inner = $null }
        }
        if ($null -eq $inner) { continue }
        $sql = "DECLARE @x nvarchar(400) = QUOTENAME(@db) + N'.sys.sp_executesql'; EXEC @x @q;"
        try {
            [void](Invoke-RunnerSql $Conn $sql 120 @{ '@db' = $o.Db; '@q' = $inner } -NoResults)
            if ($null -eq (Get-RunnerObjectState $Conn $o)) {
                $removed.Add((Get-ObjectDisplayName $o))
                Write-RunLog ("[$Server] Removed " + $o.Kind.ToLower() + ' ' + (Get-ObjectDisplayName $o) + ' (created by this run).') 'OK'
            } else {
                Write-RunLog ("[$Server] Left " + $o.Kind.ToLower() + ' ' + (Get-ObjectDisplayName $o) + ': it still holds other objects or could not be dropped.') 'WARN'
            }
        } catch {
            Write-RunLog ("[$Server] Could not remove " + (Get-ObjectDisplayName $o) + ': ' + $_.Exception.Message) 'ERROR'
        }
    }
    return , $removed
}

function Write-RunnerErrorWhere([string] $Prefix, $Err) {
    # Where the error came from (the first script lines of the stack), so a failure on a client server can be traced.
    $w = @(([string]$Err.ScriptStackTrace) -split "`r?`n" | Where-Object { $_ -match '\S' } | Select-Object -First 4)
    if ($w.Count -gt 0) { Write-RunLog ($Prefix + 'where: ' + ($w -join ' <- ')) 'INFO' }
}

function Get-RunnerErrorText($Err) {
    $e = $Err.Exception
    while ($null -ne $e.InnerException -and $e -is [System.Management.Automation.MethodInvocationException]) { $e = $e.InnerException }
    return $e.Message
}

function Get-SqlErrorNumber($Err) {
    $e = $Err.Exception
    while ($null -ne $e) { if ($e -is [System.Data.SqlClient.SqlException]) { return $e.Number }; $e = $e.InnerException }
    return 0
}

# ---------------------------------------------------------------------------------------------------------------
# Opt-in upload (Adrian 2026-12-09: "Yes, opt-in upload"). Off unless -Upload. The token comes only from the file the
# user gives (-UploadTokenFile) and is never logged. Adrian 2026-12-09 22:1x: upload with azcopy; when it is not in the
# runner's folder, download it there. One azcopy copy per file; its exit code and job summary are checked.
# Container: sqlt-paid/ready, the upload source the SQLDBA.ORG loader IMPORTS (sqlt-community/ready is record-only).
# The loader takes *.csv blobs named [A-Za-z0-9._ -], at most 200 characters and 50 MB, and routes them by name:
# 'sp_triage' -> the sp_triage import, '_sp_Blitz_' -> sp_Blitz, 'quickview' -> quickview.
# ---------------------------------------------------------------------------------------------------------------
$Script:UploadDefaultBase = 'https://sqldbaorgstorage.blob.core.windows.net/sqlt-paid/ready'
$Script:UploadMaxBytes = 50MB
$Script:UploadScripts = @('SQLDBA.ORG.sp_triage', 'sp_Blitz', 'dba_quickview')
$Script:AzCopyDownloadUrl = 'https://aka.ms/downloadazcopy-v10-windows'
$Script:AzCopyTimeoutSec = 600

function Read-RunnerUploadTarget([string] $Path) {
    # The upload address from the user's upload file. Returns @{ Base; Query; Shown } (Shown has no token). Throws a
    # plain reason that never contains the token.
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Upload is ticked, but no upload file was given (-UploadTokenFile). Nothing was run.' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('The upload file was not found: ' + $Path) }
    $line = $null
    foreach ($l in [IO.File]::ReadAllLines($Path)) {
        $l = $l.TrimStart([char]0xFEFF).Trim().Trim('"').Trim()
        if ($l -ne '' -and -not $l.StartsWith('#')) { $line = $l; break }
    }
    if ($null -eq $line) { throw ('The upload file is empty: ' + $Path) }
    if ($line -match '\A\??[A-Za-z][A-Za-z0-9-]*=') {
        $base = $Script:UploadDefaultBase
        $query = $line.TrimStart('?')
    } else {
        $u = $null
        if (-not [Uri]::TryCreate($line, [UriKind]::Absolute, [ref]$u)) { throw 'The upload file does not hold an upload address (one line: https://<account>.blob.core.windows.net/<container>/<folder>?sv=...&sig=...).' }
        $azure = ($u.Scheme -eq 'https' -and $u.Host -match '\.blob\.core\.windows\.net\z')
        $local = ($u.IsLoopback -and ($u.Scheme -eq 'http' -or $u.Scheme -eq 'https'))    # a test endpoint on this computer
        if (-not ($azure -or $local)) { throw ('The upload address must start https:// and be on blob.core.windows.net; this file points at ' + $u.Scheme + '://' + $u.Host + '. Nothing was run.') }
        if ($u.AbsolutePath.Trim('/') -eq '') { throw 'The upload address names no container. Nothing was run.' }
        $base = $u.GetLeftPart([UriPartial]::Path).TrimEnd('/')
        $query = $u.Query.TrimStart('?')
    }
    if ($query -notmatch '(\A|&)sig=[^&]+') { throw 'The upload file holds no token (no sig= part). Nothing was run.' }
    return @{ Base = $base; Query = $query; Shown = $base }
}

function Hide-RunnerSas([string] $Text, $Target) {
    # Any error text that reaches run.log or the screen: never the token.
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    if ($null -ne $Target -and -not [string]::IsNullOrEmpty($Target.Query)) { $Text = $Text.Replace($Target.Query, '<token>') }
    return [regex]::Replace($Text, '(?i)\bsig=[^&\s''"]+', 'sig=<hidden>')
}

function Get-RunnerUploadKind($Item, $Opt, [bool] $Anon, [bool] $IsPrimary) {
    # What a saved CSV contributes to the upload: 'file' (sent as it is), 'anon' (an anonymised copy is sent), '' (nothing).
    if (-not $Opt.Upload -or $Opt.PlanOnly -or -not $IsPrimary) { return '' }
    if ($Script:UploadScripts -notcontains $Item.Id) { return '' }
    if ($Opt.Anonymise) { if ($Anon) { return 'anon' } else { return '' } }
    return 'file'
}

function Save-RunnerUploadCopy($Table, [string] $Server, [string] $Item, [string] $RunDir, [string] $Stamp) {
    # With "Anonymise names": the copy that is sent. Named and labelled as the report names the instance (Instance 1, 2, ...),
    # so the real server name is in neither the file name nor its ServerName column. Returns the path relative to RunDir.
    $label = Get-ReportInstanceName $Server
    $dir = Join-Path $RunDir 'upload'
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir) }
    $p = Get-FreePath (Join-Path $dir ((Get-SafeFileName ($label -replace ' ', '')) + '_' + (Get-SafeFileName $Item) + '_' + $Stamp + '.csv'))
    Write-AppCsv $Table $p $label
    return $p.Substring($RunDir.Length + 1)
}

function Get-RunnerUploadName([string] $FileName, [string] $RunId) {
    # The blob name: the CSV's name with every character the loader refuses made '_', and the run id, so two runs never
    # clash (the loader skips a name it has seen before; the PUT refuses to overwrite).
    $stem = [regex]::Replace([IO.Path]::GetFileNameWithoutExtension($FileName), '[^A-Za-z0-9._-]', '_').Trim('.', '_')
    if ($stem -eq '') { $stem = 'results' }
    if ($stem.Length -gt 180) { $stem = $stem.Substring(0, 180).TrimEnd('.') }
    return $stem + '_r' + $RunId + '.csv'
}

function Get-RunnerAzCopyFolder {
    # The runner's own folder (Adrian: "the $pwd of the ps1 file"); the current folder only when the runner has no file.
    if ($PSCommandPath) { return (Split-Path -Parent $PSCommandPath) }
    return (Get-Location).ProviderPath
}

function Test-RunnerMicrosoftSigned([string] $Path) {
    # '' when the file has a Valid Authenticode signature from Microsoft Corporation; else the plain reason.
    $s = Get-AuthenticodeSignature -LiteralPath $Path
    if ($s.Status -ne 'Valid') { return ('its signature is ' + $s.Status + $(if ($s.StatusMessage) { ' (' + $s.StatusMessage + ')' } else { '' })) }
    $sub = [string]$s.SignerCertificate.Subject
    if ($sub -notmatch '(\A|,\s*)CN=Microsoft Corporation(,|\z)' -or $sub -notmatch '(\A|,\s*)O=Microsoft Corporation(,|\z)') { return ('it is signed by ' + $sub + ', not by Microsoft Corporation') }
    return ''
}

function Save-RunnerDownload([string] $Url, [string] $OutFile) {
    # One download over HTTPS (TLS 1.2), through the system proxy with this user's credentials.
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $wc = New-Object Net.WebClient
    try {
        if ($null -ne $wc.Proxy) { $wc.Proxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials }
        $wc.DownloadFile($Url, $OutFile)
    } finally { $wc.Dispose() }
}

function Get-RunnerAzCopy([string] $Folder, [bool] $Download = $true) {
    # azcopy.exe in $Folder, downloaded from Microsoft when missing (only with $Download). Returns @{ Path; Downloaded }
    # (Path '' = not there and not downloaded). Throws a plain reason; an azcopy.exe that is not signed by Microsoft is never run.
    $path = Join-Path $Folder 'azcopy.exe'
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $why = Test-RunnerMicrosoftSigned $path
        if ($why -ne '') { throw ('azcopy.exe in ' + $Folder + ' was NOT run: ' + $why + '. Delete it (the runner then downloads it from Microsoft), or untick Upload.') }
        return @{ Path = $path; Downloaded = $false }
    }
    if (-not $Download) { return @{ Path = ''; Downloaded = $false } }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('SQLDBA-azcopy-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
    [void](New-Item -ItemType Directory -Path $tmp)
    try {
        $zip = Join-Path $tmp 'azcopy.zip'
        try { Save-RunnerDownload $Script:AzCopyDownloadUrl $zip }
        catch { throw ('azcopy.exe is not in ' + $Folder + ' and could not be downloaded from Microsoft (' + $Script:AzCopyDownloadUrl + '): ' + $_.Exception.Message + ' Put azcopy.exe next to the runner, or untick Upload.') }
        $exe = Join-Path $tmp 'azcopy.exe'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        try { $z = [IO.Compression.ZipFile]::OpenRead($zip) }
        catch { throw ('the download from ' + $Script:AzCopyDownloadUrl + ' is not a zip file: azcopy.exe was not installed. Put azcopy.exe next to the runner, or untick Upload.') }
        try {
            $e = @($z.Entries | Where-Object { $_.Name -ieq 'azcopy.exe' })
            if ($e.Count -ne 1) { throw ('the download from ' + $Script:AzCopyDownloadUrl + ' holds ' + $e.Count + ' azcopy.exe files, not 1: nothing was installed. Put azcopy.exe next to the runner, or untick Upload.') }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e[0], $exe, $true)
        } finally { $z.Dispose() }
        $why = Test-RunnerMicrosoftSigned $exe
        if ($why -ne '') { throw ('the azcopy.exe downloaded from ' + $Script:AzCopyDownloadUrl + ' was NOT installed or run: ' + $why + '.') }
        try { Move-Item -LiteralPath $exe -Destination $path }
        catch { throw ('azcopy.exe was downloaded and is signed by Microsoft, but it cannot be saved in ' + $Folder + ': ' + $_.Exception.Message) }
        return @{ Path = $path; Downloaded = $true }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Invoke-RunnerAzCopyProcess([string] $AzCopy, [string[]] $Arguments, [int] $TimeoutSec) {
    # Runs azcopy with its log and job-plan files in a private folder that is removed after (they can hold the address).
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('SQLDBA-azcopy-job-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
    [void](New-Item -ItemType Directory -Path $tmp)
    try {
        $psi = New-Object Diagnostics.ProcessStartInfo
        $psi.FileName = $AzCopy
        $psi.Arguments = ConvertTo-ArgumentString $Arguments
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $psi.EnvironmentVariables['AZCOPY_LOG_LOCATION'] = Join-Path $tmp 'log'
        $psi.EnvironmentVariables['AZCOPY_JOB_PLAN_LOCATION'] = Join-Path $tmp 'plan'
        $p = [Diagnostics.Process]::Start($psi)
        $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($TimeoutSec * 1000)) {
            try { $p.Kill() } catch { }
            [void]$p.WaitForExit(10000)
            return @{ Exit = -1; Out = ''; Err = ('azcopy did not finish within ' + $TimeoutSec + ' s and was stopped') }
        }
        $p.WaitForExit()
        return @{ Exit = $p.ExitCode; Out = [string]$o.Result; Err = [string]$e.Result }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Send-RunnerBlob([string] $AzCopy, $Target, [string] $Name, [string] $Path) {
    # ONE azcopy copy of one file to the exact address. Returns @{ Exit; Error } ('' = sent). Sent means: azcopy exit 0
    # AND its job summary says Completed, 1 transfer completed, none failed, none skipped (--overwrite=false skips a
    # blob that is already there: that is NOT a success).
    $dst = $Target.Base + '/' + [Uri]::EscapeDataString($Name) + '?' + $Target.Query
    $r = Invoke-RunnerAzCopyProcess $AzCopy @('copy', $Path, $dst, '--overwrite=false', '--from-to=LocalBlob', '--blob-type=BlockBlob', '--check-length=true', '--output-type=json', '--log-level=ERROR') $Script:AzCopyTimeoutSec
    $end = $null
    $why = New-Object System.Collections.Generic.List[string]
    foreach ($line in ($r.Out -split "`r?`n")) {
        if ($line -notmatch '\A\s*\{') { continue }
        try { $m = $line | ConvertFrom-Json } catch { continue }
        $c = [string]$m.MessageContent
        if ($m.MessageType -eq 'EndOfJob' -or $m.MessageType -eq 'Progress') {
            try {
                $j = $c | ConvertFrom-Json
                if ($m.MessageType -eq 'EndOfJob') { $end = $j }
                foreach ($ft in @($j.FailedTransfers)) { if ($null -ne $ft -and [string]$ft.ErrorCode -ne '' -and [string]$ft.ErrorCode -ne '0') { $why.Add('HTTP ' + $ft.ErrorCode) } }
            } catch { }
        }
        elseif ($c -match 'RESPONSE (\d{3})') { $x = 'HTTP ' + $Matches[1]; if ($c -match 'ERROR CODE: ([A-Za-z]+)') { $x += ' ' + $Matches[1] }; $why.Add($x) }
        elseif ($m.MessageType -eq 'Error') { $why.Add(($c -split "`r?`n")[0]) }
    }
    if ($null -ne $end) {
        $done = 0; $failed = 0; $skipped = 0
        [void][int]::TryParse([string]$end.TransfersCompleted, [ref]$done); [void][int]::TryParse([string]$end.TransfersFailed, [ref]$failed); [void][int]::TryParse([string]$end.TransfersSkipped, [ref]$skipped)
        if ($r.Exit -eq 0 -and [string]$end.JobStatus -eq 'Completed' -and $done -eq 1 -and $failed -eq 0 -and $skipped -eq 0) { return @{ Exit = 0; Error = '' } }
        $text = 'azcopy exit ' + $r.Exit + ', job ' + $end.JobStatus + ' (' + $done + ' sent, ' + $failed + ' failed, ' + $skipped + ' skipped)'
        if ($skipped -gt 0) { $text += ': a file of this name is already there; it was not overwritten' }
    } else {
        $text = 'azcopy exit ' + $r.Exit + ' and no job summary'
        $err = ($r.Err.Trim() -split "`r?`n")[0]
        if ($err) { $why.Add($err) }
    }
    $u = @($why | Select-Object -Unique)
    if ($u.Count -gt 0) { $text += ': ' + ($u -join '; ') }
    if ($u -match 'HTTP 403') { $text += ' (the token was refused: expired, or not allowed to create files here)' }
    if ($text.Length -gt 500) { $text = $text.Substring(0, 500) + '...' }
    return @{ Exit = $r.Exit; Error = $text }
}

function Invoke-RunnerUpload($Target, [string] $RunDir, $Result, [string] $RunId, $AzCopy) {
    # Sends every file the run marked for upload, with azcopy ($AzCopy from Get-RunnerAzCopy). Returns the manifest's
    # upload record; ok is $false when any file was not sent or there was nothing to send. Each failure is also a run error.
    $out = [ordered]@{ ticked = $true; destination = $Target.Shown; runId = $RunId; ok = $true; sent = 0; failed = 0; skipped = ''; azcopy = [ordered]@{ path = [string]$AzCopy.Path; downloaded = [bool]$AzCopy.Downloaded }; files = @() }
    $list = @($Result.Files | Where-Object { $_.Upload })
    if ($list.Count -eq 0) {
        $out.ok = $false; $out.skipped = 'nothing to send: no sp_triage, sp_Blitz or quickview results were saved'
        Write-RunLog ('Upload FAILED: ' + $out.skipped + '. Nothing was sent.') 'ERROR'
        $Result.Errors.Add(@{ Server = ''; Script = '(upload)'; Error = $out.skipped })
        return $out
    }
    # Checked again just before use: the run can take hours, and the file is in a folder the user can write to.
    $why = 'azcopy.exe was not found'
    if ($AzCopy.Path -and (Test-Path -LiteralPath $AzCopy.Path -PathType Leaf)) { $why = Test-RunnerMicrosoftSigned $AzCopy.Path; if ($why -ne '') { $why = $AzCopy.Path + ' was NOT run: ' + $why } }
    if ($why -ne '') {
        $out.ok = $false; $out.skipped = 'nothing was sent: ' + $why
        Write-RunLog ('Upload FAILED: ' + $out.skipped + '.') 'ERROR'
        $Result.Errors.Add(@{ Server = ''; Script = '(upload)'; Error = $out.skipped })
        return $out
    }
    Write-RunLog ('Upload: sending ' + $list.Count + ' file(s) to ' + $Target.Shown + ' with ' + $AzCopy.Path + ' (one azcopy copy each).')
    $noAnswer = ''
    try {
        foreach ($f in $list) {
            $local = Join-Path $RunDir $f.Upload
            $name = Get-RunnerUploadName (Split-Path -Leaf $f.Upload) $RunId
            $rec = [ordered]@{ file = [string]$f.Upload; blob = $name; bytes = 0; sha256 = ''; azcopyExit = $null; ok = $false; error = '' }
            try {
                $rec.bytes = (Get-Item -LiteralPath $local).Length
                $rec.sha256 = Get-RunnerFileSha256 $local
                if ($rec.bytes -gt $Script:UploadMaxBytes) { throw ('larger than ' + ($Script:UploadMaxBytes / 1MB) + ' MB, the most the SQLDBA.ORG loader takes: send it another way (it is in the zip)') }
                if ($noAnswer -ne '') { throw ('not tried: ' + $noAnswer) }
                $r = Send-RunnerBlob $AzCopy.Path $Target $name $local
                $rec.azcopyExit = $r.Exit
                if ($r.Exit -eq -1) { $noAnswer = 'the file before it got no answer within ' + $Script:AzCopyTimeoutSec + ' s' }
                if ($r.Error -eq '') { $rec.ok = $true } else { $rec.error = $r.Error }
            } catch { $rec.error = $_.Exception.Message }
            $rec.error = Hide-RunnerSas $rec.error $Target
            if ($rec.ok) { $out.sent++; Write-RunLog ('Upload: sent ' + $rec.file + ' as ' + $name + ' (' + $rec.bytes + ' bytes; azcopy exit 0, job Completed).') 'OK' }
            else {
                $out.failed++; $out.ok = $false
                Write-RunLog ('Upload FAILED: ' + $rec.file + ': ' + $rec.error) 'ERROR'
                $Result.Errors.Add(@{ Server = [string]$f.Server; Script = '(upload)'; Error = ('upload of ' + $rec.file + ' failed: ' + $rec.error) })
            }
            $out.files += $rec
        }
    } finally { }
    if ($out.ok) { Write-RunLog ('Upload: all ' + $out.sent + ' file(s) sent.') 'OK' }
    else { Write-RunLog ('Upload: ' + $out.failed + ' of ' + $list.Count + ' file(s) NOT sent (see above). Send the zip another way, or run again.') 'ERROR' }
    return $out
}

function Get-RunnerUploadExit([int] $Exit, $Upload) {
    # A failed upload ends the run with 7, unless a worse code is already set (4 no server, 5 cancelled, 6 settings).
    if ($null -ne $Upload -and $Upload.ticked -and -not $Upload.ok -and ($Exit -eq 0 -or $Exit -eq 1)) { return 7 }
    return $Exit
}

function Invoke-RunnerScript($Conn, $Item, [string] $Server, [string] $RunDir, [bool] $Install, $Opt, $Result, [bool] $ReuseOnly = $false) {
    # Install (when the plan says so), run, save. Returns $true when the script did all it was asked to.
    $ok = $true
    $title = $Item.Id
    $anon = [bool]$Opt.Anonymise -and -not [string]::IsNullOrEmpty($Item.AnonExec)
    $Script:InfoMessages.Clear()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $use = Get-RunnerUseTarget $Item
    try {
        [void](Invoke-RunnerSql $Conn $use 60 -NoResults)
        if ($Install) {
            if ($null -eq $Item.Batches) { $Item.Batches = Split-SqlBatches (Get-RunnerInstallText $Item) }
            Write-RunLog ("[$Server] $title : installing from " + $Item.SqlFileName + ' (' + $Item.Batches.Count + ' batches)')
            foreach ($bt in $Item.Batches) {
                if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
                try { [void](Invoke-RunnerSql $Conn $bt $Opt.QueryTimeout -NoResults) }
                catch {
                    # As the app: "already exists" (2714, 15233) is not an error; any other batch error is reported and
                    # the install goes on, then the procedure's presence decides.
                    $num = Get-SqlErrorNumber $_
                    if ($num -ne 2714 -and $num -ne 15233) { Write-RunLog ("[$Server] $title : install batch error " + $num + ': ' + (Get-RunnerErrorText $_)) 'WARN' }
                }
            }
            [void](Invoke-RunnerSql $Conn $use 60 -NoResults)
            foreach ($o in $Item.Objects) {
                if ($null -eq (Get-RunnerObjectState $Conn $o)) { throw ('the install did not create ' + (Get-ObjectDisplayName $o) + '.') }
            }
        }
        $sets = New-Object System.Collections.Generic.List[object]
        # One check that errors inside a script must not lose the script's other results: while its results are read,
        # errors of severity 11-16 are recorded (InfoMessage) and the read goes on. Severity 17 and up still stops it.
        $Script:UserErrors = New-Object System.Collections.Generic.List[string]
        $Conn.FireInfoMessageEventOnUserErrors = $true
        try {
        if (-not $ReuseOnly -and ($Item.ExecIsScript -or -not [string]::IsNullOrWhiteSpace($Item.Exec))) {
            if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
            if ($Item.ExecIsScript) { $execText = Get-RunnerScriptText $Item; Write-RunLog ("[$Server] $title : running the file " + $Item.SqlFileName + ' (read-only)') }
            elseif ($anon) { $execText = Get-RunnerTargetExec $Item $Item.AnonExec; Write-RunLog ("[$Server] $title : Anonymise names: running " + $execText.Trim() + ' (it writes nothing to its table; its own result is saved).') }
            else { $execText = Get-RunnerTargetExec $Item $Item.Exec; Write-RunLog ("[$Server] $title : running " + $execText.Trim()) }
            $ds = Invoke-RunnerSql $Conn $execText $Opt.QueryTimeout
            if ($anon) { $Script:AnonRan++ }
            foreach ($t in $ds.Tables) { $sets.Add(@{ Table = $t; FromOutput = $false }) }
            [void](Invoke-RunnerSql $Conn $use 60 -NoResults)
        }
        if (-not $anon -and -not [string]::IsNullOrWhiteSpace($Item.Output)) {
            if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
            $ds = Invoke-RunnerSql $Conn (ConvertTo-RunnerTargetSql (ConvertFrom-RunnerToken $Item.Output)) $Opt.QueryTimeout
            foreach ($t in $ds.Tables) { $sets.Add(@{ Table = $t; FromOutput = $true }) }
            [void](Invoke-RunnerSql $Conn $use 60 -NoResults)
        }
        } finally { if ($Conn.State -eq 'Open') { $Conn.FireInfoMessageEventOnUserErrors = $false } }
        $userErrors = @($Script:UserErrors)
        $Script:UserErrors = $null
        # The app's CSV is result set number OutputIndex of the output query (or of the run, for a script without one).
        $primary = $null
        if ($Item.Export) {
            $cands = @($sets | Where-Object { $_.FromOutput })
            $idx = $Item.OutputIndex
            if ([string]::IsNullOrWhiteSpace($Item.Output) -or $anon) { $cands = @($sets | ForEach-Object { $_ }) }
            if ($anon) { $idx = $Item.AnonIndex }
            if ($cands.Count -gt $idx) { $primary = $cands[$idx] }
        }
        # The app's file-name stamp: invariant (Gregorian) calendar, whatever the regional format.
        $stamp = (Get-Date).ToString('yyyyMMdd_HHmmss', [Globalization.CultureInfo]::InvariantCulture)
        $serverPart = Get-RunnerFileServerName $Server
        $resLabel = 'result'
        if ($ReuseOnly) { $resLabel = 'result (the latest results already on the server; not re-run)' }
        $k = 0
        foreach ($s in $sets) {
            $k++
            $isPrimary = ($null -ne $primary -and [object]::ReferenceEquals($s, $primary))
            if ($isPrimary) {
                if ($s.Table.Rows.Count -eq 0) { Add-ReportSection $Server $Item $resLabel $s.Table ''; Save-DocSource $Server $Item $s.Table ''; continue }    # the app writes no file for an empty result
                $path = Get-FreePath (Join-Path $RunDir ($serverPart + '_' + (Get-SafeFileName $Item.CsvName) + '_' + $stamp + '.csv'))
                Write-AppCsv $s.Table $path $Server
            } else {
                $more = Join-Path $RunDir 'more'
                if (-not (Test-Path -LiteralPath $more)) { [void](New-Item -ItemType Directory -Path $more) }
                $path = Get-FreePath (Join-Path $more ($serverPart + '_' + (Get-SafeFileName $Item.CsvName) + '_set' + $k + '_' + $stamp + '.csv'))
                Write-AppCsv $s.Table $path ''
            }
            $rel = $path.Substring($RunDir.Length + 1)
            if ($isPrimary) { Save-DocSource $Server $Item $s.Table $rel }
            Add-ReportSection $Server $Item $(if ($isPrimary) { $resLabel } else { 'extra result set ' + $k }) $s.Table $rel
            $upRel = ''
            $upKind = Get-RunnerUploadKind $Item $Opt $anon $isPrimary
            if ($upKind -eq 'file') { $upRel = $rel }
            elseif ($upKind -eq 'anon') { $upRel = Save-RunnerUploadCopy $s.Table $Server $Item.CsvName $RunDir $stamp }
            $Result.Files.Add(@{ Server = $Server; Script = $Item.Id; File = $rel; Rows = $s.Table.Rows.Count; Columns = $s.Table.Columns.Count; Sha256 = (Get-RunnerFileSha256 $path); Upload = $upRel })
            Write-RunLog ("[$Server] $title : saved " + $s.Table.Rows.Count + ' rows to ' + $rel)
        }
        if ($Item.Export -and ($null -eq $primary -or $primary.Table.Rows.Count -eq 0)) {
            if ($Item.EmptyIsNormal) { Write-RunLog ("[$Server] $title : no findings (an empty result is normal for this script).") }
            else { Write-RunLog ("[$Server] $title : the run returned no rows to save.") 'WARN' }
        }
        if ($userErrors.Count -gt 0) {
            # Partial result: what it returned is saved above; the errors are recorded and the script counts as failed.
            $ok = $false
            foreach ($ue in ($userErrors | Select-Object -First 20)) { Write-RunLog ("[$Server] $title : error inside the script: " + $ue) 'ERROR' }
            if ($userErrors.Count -gt 20) { Write-RunLog ("[$Server] $title : " + ($userErrors.Count - 20) + ' more errors (see messages\).') 'ERROR' }
            Write-RunLog ("[$Server] $title : finished with " + $userErrors.Count + ' error(s) after ' + [int]$sw.Elapsed.TotalSeconds + ' s; the ' + $sets.Count + ' result set(s) it returned are saved.') 'WARN'
            $Result.Errors.Add(@{ Server = $Server; Script = $Item.Id; Error = ('finished with ' + $userErrors.Count + ' error(s), partial results saved; first: ' + $userErrors[0]) })
        } else { Write-RunLog ("[$Server] $title : done in " + [int]$sw.Elapsed.TotalSeconds + ' s.') 'OK' }
    } catch {
        $ok = $false
        $msg = Get-RunnerErrorText $_
        if ($msg -eq 'Cancelled by the user.') { throw }
        Write-RunLog ("[$Server] $title : FAILED after " + [int]$sw.Elapsed.TotalSeconds + ' s: ' + $msg) 'ERROR'
        Write-RunnerErrorWhere "[$Server] $title : " $_
        $Result.Errors.Add(@{ Server = $Server; Script = $Item.Id; Error = $msg })
        try { if ($Conn.State -eq 'Open') { [void](Invoke-RunnerSql $Conn 'USE [master];' 60 -NoResults) } } catch { }
    } finally {
        if ($Script:InfoMessages.Count -gt 0) {
            $mdir = Join-Path $RunDir 'messages'
            if (-not (Test-Path -LiteralPath $mdir)) { [void](New-Item -ItemType Directory -Path $mdir) }
            $mp = Join-Path $mdir ((Get-RunnerFileServerName $Server) + '_' + (Get-SafeFileName $Item.CsvName) + '.txt')
            [IO.File]::AppendAllText($mp, (Protect-RunnerText (($Script:InfoMessages -join "`r`n") + "`r`n")), (New-Object Text.UTF8Encoding($true)))
            $Script:InfoMessages.Clear()
        }
    }
    return $ok
}

# ---------------------------------------------------------------------------------------------------------------
# Read-only mode: the SQLTriage corpus checks, one plain query each. Each query returns one row: result (PASS, FAIL,
# WARN, INFO or SKIP), message, count and, for checks that name objects, offenders (XML). The queries only read; they
# use session #temp tables and table variables at most. Nothing is installed, and no setting is changed.
# The checks are embedded as gzip + base64 of UTF-8 lines, one check per line, fields tab-separated and each field
# base64 (Windows PowerShell 5.1's ConvertFrom-Json refuses text this large).
# ---------------------------------------------------------------------------------------------------------------
function Get-RunnerCorpus {
    if ($null -ne $Script:Corpus) { return $Script:Corpus }
    $gz = [Convert]::FromBase64String(($CorpusData -replace '\s', ''))
    $in = New-Object IO.MemoryStream(, $gz)
    $unzip = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
    $out = New-Object IO.MemoryStream
    try { $unzip.CopyTo($out) } finally { $unzip.Dispose(); $in.Dispose() }
    $bytes = $out.ToArray()
    $sha = Get-RunnerSha256 $bytes
    if ($sha -ne $CorpusSha256) { throw ('The bundled corpus checks do not match their SHA-256 (expected ' + $CorpusSha256 + ', got ' + $sha + '). This runner file was changed after it was built. Download it again.') }
    $utf8 = New-Object Text.UTF8Encoding($false)
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($line in $utf8.GetString($bytes).Split([char]10)) {
        if ($line.Trim() -eq '') { continue }
        $f = @($line.Split([char]9) | ForEach-Object { $utf8.GetString([Convert]::FromBase64String($_)) })
        $list.Add(@{ Id = $f[0]; DisplayId = $f[1]; Title = $f[2]; Category = $f[3]; Severity = $f[4]; Editions = $f[5]; Scope = $f[6]; Sql = $f[7] })
    }
    if ($list.Count -ne $CorpusCount) { throw ('The bundled corpus holds ' + $list.Count + ' checks, not ' + $CorpusCount + '.') }
    $Script:Corpus = $list.ToArray()
    return $Script:Corpus
}

function Get-RunnerCorpusItem {
    return @{ Id = 'corpus_checks'; Order = 1000; Title = ('SQLTriage corpus checks (' + $CorpusCount + ' read-only queries)'); CsvName = 'corpus_checks'; Exec = ''; Output = ''
        Note = ''; Sha256 = $CorpusSha256; Source = $CorpusSource; SqlFileName = $CorpusSqlFileName; ObjectText = 'creates nothing'; RunText = ''; AnonExec = ''
        OutputIndex = 0; AnonIndex = -1; Timeout = $CheckTimeout; Default = $true; Export = $true; EmptyIsNormal = $false; Install = $false; ExecIsScript = $false
        Requires = @(); SkipOnEngineEdition = @(); Objects = @(); Writes = @(); Batches = $null; TargetParams = '' }
}

$CorpusRank = @{ 'FAIL' = 0; 'WARN' = 1; 'ERROR' = 2; 'TIMEOUT' = 2; 'NO ACCESS' = 3; 'NO RESULT' = 3; 'INFO' = 4; 'SKIP' = 5; 'PASS' = 6 }
$CorpusSeverityRank = @{ 'Critical' = 0; 'High' = 1; 'Medium' = 2; 'Low' = 3; 'Info' = 4 }
# SQL Server errors that mean "this login may not see it", not "the check is broken" (the app's cannot-see state).
$CorpusNoAccess = @(229, 230, 262, 297, 300, 916, 8189, 15151, 15247)

function Invoke-RunnerCorpus([ref] $ConnRef, [string] $Server, [string] $RunDir, $Opt, $Result) {
    $checks = @(Get-RunnerCorpus)
    $n = $checks.Count
    $item = Get-RunnerCorpusItem
    $cols = @('check_id', 'display_id', 'title', 'category', 'severity', 'result', 'message', 'count', 'offenders', 'seconds', 'error', 'engine_editions', 'scope')
    $dt = New-Object System.Data.DataTable 'corpus_checks'
    $dt.Locale = [Globalization.CultureInfo]::InvariantCulture
    foreach ($c in $cols) { [void]$dt.Columns.Add($c, [string]) }
    [void]$dt.Columns.Add('rank', [int]); [void]$dt.Columns.Add('sevrank', [int])
    $Script:InfoMessages.Clear()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Write-RunLog ("[$Server] corpus_checks : running " + $n + ' checks, one read-only query each, ' + $Opt.CheckTimeout + ' s each at most (corpus ' + $CorpusSource + ')')
    $i = 0
    try {
        foreach ($c in $checks) {
            $i++
            if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
            if ($i % 10 -eq 1) { Set-RunnerProgress ("$Server : corpus check " + $i + ' of ' + $n) }
            $row = $dt.NewRow()
            $row['check_id'] = $c.Id; $row['display_id'] = $c.DisplayId; $row['title'] = $c.Title; $row['category'] = $c.Category; $row['severity'] = $c.Severity
            $row['engine_editions'] = $c.Editions; $row['scope'] = $c.Scope
            $t0 = [Diagnostics.Stopwatch]::StartNew()
            try {
                $conn = $ConnRef.Value
                if ($conn.State -ne 'Open') { $conn.Dispose(); $conn = New-RunnerConnection $Server $Opt; $ConnRef.Value = $conn }
                $ds = Invoke-RunnerSql $conn ("USE [master];`r`n" + $c.Sql) $Opt.CheckTimeout
                $tbl = $null
                foreach ($tb in $ds.Tables) { if ($tb.Columns.Contains('result')) { $tbl = $tb } }
                if ($null -eq $tbl -or $tbl.Rows.Count -eq 0) { $row['result'] = 'NO RESULT'; $row['message'] = 'The check returned no result row.' }
                else {
                    $r = $tbl.Rows[0]
                    $row['result'] = ([string](Get-ReportValue $r['result'])).Trim().ToUpperInvariant()
                    if ($tbl.Columns.Contains('message')) { $row['message'] = Get-ReportValue $r['message'] }
                    if ($tbl.Columns.Contains('count')) { $row['count'] = Get-ReportValue $r['count'] }
                    if ($tbl.Columns.Contains('offenders')) { $row['offenders'] = Get-ReportValue $r['offenders'] }
                    if ([string]$row['result'] -eq '') { $row['result'] = 'NO RESULT' }
                }
            } catch {
                $num = Get-SqlErrorNumber $_
                $msg = Get-RunnerErrorText $_
                if ($num -eq -2 -or $msg -match '(?i)timeout expired') { $row['result'] = 'TIMEOUT' }
                elseif ($CorpusNoAccess -contains $num) { $row['result'] = 'NO ACCESS' }
                else { $row['result'] = 'ERROR' }
                $row['error'] = $(if ($num -ne 0) { 'Msg ' + $num + ': ' } else { '' }) + $msg
                if ($msg -eq 'Cancelled by the user.') { throw }
            }
            $row['seconds'] = ([Math]::Round($t0.Elapsed.TotalSeconds, 2)).ToString([Globalization.CultureInfo]::InvariantCulture)
            $rk = 2; if ($CorpusRank.ContainsKey([string]$row['result'])) { $rk = $CorpusRank[[string]$row['result']] }
            $row['rank'] = $rk
            $sv = 5; if ($CorpusSeverityRank.ContainsKey([string]$c.Severity)) { $sv = $CorpusSeverityRank[[string]$c.Severity] }
            $row['sevrank'] = $sv
            $dt.Rows.Add($row)
        }
    } finally {
        if ($Script:InfoMessages.Count -gt 0) {
            $mdir = Join-Path $RunDir 'messages'
            if (-not (Test-Path -LiteralPath $mdir)) { [void](New-Item -ItemType Directory -Path $mdir) }
            [IO.File]::AppendAllText((Join-Path $mdir ((Get-RunnerFileServerName $Server) + '_corpus_checks.txt')), (Protect-RunnerText (($Script:InfoMessages -join "`r`n") + "`r`n")), (New-Object Text.UTF8Encoding($true)))
            $Script:InfoMessages.Clear()
        }
    }
    $dt.DefaultView.Sort = 'rank ASC, sevrank ASC, check_id ASC'
    $sorted = $dt.DefaultView.ToTable($false, [string[]]$cols)
    $counts = [ordered]@{}
    foreach ($r in $sorted.Rows) { $k = [string]$r['result']; if (-not $counts.Contains($k)) { $counts[$k] = 0 }; $counts[$k]++ }
    $sum = New-Object System.Data.DataTable 'corpus_summary'
    [void]$sum.Columns.Add('result', [string]); [void]$sum.Columns.Add('checks', [string])
    foreach ($k in $counts.Keys) { [void]$sum.Rows.Add($k, [string]$counts[$k]) }
    $stamp = (Get-Date).ToString('yyyyMMdd_HHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $path = Get-FreePath (Join-Path $RunDir ((Get-RunnerFileServerName $Server) + '_corpus_checks_' + $stamp + '.csv'))
    Write-AppCsv $sorted $path $Server
    $rel = $path.Substring($RunDir.Length + 1)
    Add-ReportSection $Server $item 'summary by result' $sum ''
    Add-ReportSection $Server $item 'every check, problems first' $sorted $rel
    $Result.Files.Add(@{ Server = $Server; Script = $item.Id; File = $rel; Rows = $sorted.Rows.Count; Columns = $sorted.Columns.Count; Sha256 = (Get-RunnerFileSha256 $path) })
    $parts = @($counts.Keys | ForEach-Object { $_ + ' ' + $counts[$_] }) -join ', '
    Write-RunLog ("[$Server] corpus_checks : " + $sorted.Rows.Count + ' checks in ' + [int]$sw.Elapsed.TotalSeconds + ' s: ' + $parts + '. Saved to ' + $rel) 'OK'
    $bad = 0; foreach ($k in 'ERROR', 'TIMEOUT') { if ($counts.Contains($k)) { $bad += $counts[$k] } }
    if ($bad -gt 0) { Write-RunLog ("[$Server] corpus_checks : " + $bad + ' check(s) could not run (ERROR or TIMEOUT; the error column says why). The other results are complete.') 'WARN' }
    return $true
}

function Invoke-ServerRun([string] $Server, $Items, $Opt, [string] $RunDir, $Result) {
    $sr = @{ Server = $Server; Connected = $false; Version = ''; Sysadmin = $false; EngineEdition = 0; NotApplicable = @(); Plan = @(); Created = @(); Removed = @(); SettingsPutBack = @(); Failed = @(); Ok = @() }
    $Result.Servers.Add($sr)
    Set-RunnerProgress ("$Server : connecting")
    $conn = $null
    try {
        $conn = New-RunnerConnection $Server $Opt
    } catch {
        # Stop now during an Entra sign-in: the run is cancelled, not a server that could not be reached.
        if ($_.Exception.Message -eq 'Cancelled by the user.') { Write-RunLog "[$Server] Cancelled by the user during the sign-in." 'WARN'; $Result.Cancelled = $true; return }
        Write-RunLog ("[$Server] Could not connect: " + $_.Exception.Message) 'ERROR'
        $Result.Errors.Add(@{ Server = $Server; Script = '(connect)'; Error = $_.Exception.Message })
        $Script:Status.Done += $Items.Count
        Set-RunnerProgress ("$Server : could not connect")
        return
    }
    $configBefore = $null
    $plan = $null
    $created = New-Object System.Collections.Generic.List[object]
    try {
        $sr.Connected = $true
        $q = "SELECT @@SERVERNAME AS server_name, CONVERT(nvarchar(128), SERVERPROPERTY('ProductVersion')) AS version, CONVERT(nvarchar(128), SERVERPROPERTY('Edition')) AS edition, IS_SRVROLEMEMBER('sysadmin') AS is_sysadmin, SUSER_SNAME() AS login_name, CONVERT(int, SERVERPROPERTY('EngineEdition')) AS engine_edition, " +
            "ISNULL(STUFF(ISNULL(CASE WHEN IS_SRVROLEMEMBER('sysadmin') = 1 THEN ', sysadmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('securityadmin') = 1 THEN ', securityadmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('serveradmin') = 1 THEN ', serveradmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('setupadmin') = 1 THEN ', setupadmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('processadmin') = 1 THEN ', processadmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('diskadmin') = 1 THEN ', diskadmin' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('dbcreator') = 1 THEN ', dbcreator' END, '') + ISNULL(CASE WHEN IS_SRVROLEMEMBER('bulkadmin') = 1 THEN ', bulkadmin' END, ''), 1, 2, ''), '(none; public only)') AS server_roles, " +
            "HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER STATE') AS vss, HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW ANY DEFINITION') AS vad;"
        $info = (Invoke-RunnerSql $conn $q 60).Tables[0].Rows[0]
        $sr.Version = [string]$info.version
        $sr.Sysadmin = ([string]$info.is_sysadmin -eq '1')
        $ee = 0; [void][int]::TryParse([string]$info.engine_edition, [ref]$ee); $sr.EngineEdition = $ee
        Add-RunnerAnonName ([string]$info.server_name) (Get-RunnerAnonLabel $Server) 'reported (@@SERVERNAME)'
        Write-RunLog ("[$Server] Connected: " + $info.server_name + ', SQL Server ' + $info.version + ' ' + $info.edition + ' (engine edition ' + $ee + $(if ($DocEngineNames.ContainsKey($ee)) { ': ' + $DocEngineNames[$ee] } else { '' }) + ')')
        # Who the scripts run as, so a permission refusal can be told apart from a platform refusal (Managed Instance).
        Write-RunLog ("[$Server] Login " + $info.login_name + ': server roles ' + $info.server_roles + '; VIEW SERVER STATE ' + $(if ([string]$info.vss -eq '1') { 'yes' } else { 'no' }) + ', VIEW ANY DEFINITION ' + $(if ([string]$info.vad -eq '1') { 'yes' } else { 'no' }) + '; sysadmin=' + $sr.Sysadmin)
        if (-not $sr.Sysadmin) { Write-RunLog "[$Server] This login is not sysadmin: some scripts may fail or return less. The runner does not change permissions." 'WARN' }
        $plan = Get-ServerPlan $conn $Items $Opt $sr.EngineEdition
        $sr.Plan = @($plan | ForEach-Object { @{ Script = $_.Script; Kind = $_.Kind; Object = $_.Object; Action = $_.Action; Text = $_.Text; Advice = [string]$_.Advice } })
        Write-ServerPlan $Server $plan
        if ($Opt.PlanOnly) { $Script:Status.Done += $Items.Count; return }
        $Script:CleanupPlanned = @($plan | Where-Object { $_.Action -eq 'Create' -and $null -ne $_.Obj } | ForEach-Object { $_.Obj })
        $Script:CleanupRunDir = $RunDir
        $configBefore = Get-RunnerConfig $conn
        Write-RunLog ("[$Server] Recorded " + $configBefore.Count + ' server settings (sys.configurations) before the run.')
        if (-not $Opt.ReadOnly) { Save-CleanupState $Server $configBefore $created $Opt }
        foreach ($sr0 in @($plan | Where-Object { $_.IsTargetSchema -and $_.Action -eq 'Create' })) {
            # The target schema, before the first install. CREATE SCHEMA runs alone in its own batch (sp_executesql).
            $q = "DECLARE @x nvarchar(400) = QUOTENAME(@db) + N'.sys.sp_executesql'; EXEC @x @q;"
            [void](Invoke-RunnerSql $conn $q 60 @{ '@db' = $sr0.Obj.Db; '@q' = ('CREATE SCHEMA ' + (Get-QuotedName $sr0.Obj.Name) + ';') } -NoResults)
            Write-RunLog ("[$Server] Created schema " + $sr0.Object + ' (the target schema).') 'OK'
        }
        foreach ($b in $Items) {
            if (Test-RunnerCancel) { throw 'Cancelled by the user.' }
            Set-RunnerProgress ("$Server : " + $b.Title)
            $rows = @($plan | Where-Object { $_.Script -eq $b.Id })
            if (@($b.SkipOnEngineEdition) -contains $sr.EngineEdition) {
                # A hard skip, not an error: this script is not for this platform (it reads the registry, services or
                # proxies, or changes settings, that the platform does not have). Nothing is installed or run.
                Write-RunLog ("[$Server] " + $b.Id + ' : not applicable on ' + (Get-RunnerEngineName $sr.EngineEdition) + ': not run, nothing installed.')
                $sr.NotApplicable += $b.Id
                Set-RunnerProgress ("$Server : " + $b.Title + ' not applicable') -Step
                continue
            }
            if (@($rows | Where-Object { $_.Action -eq 'Skip' }).Count -gt 0) {
                $why = $b.Id + ' did not run: ' + (@($rows | Where-Object { $_.Action -eq 'Skip' })[0].Text) + '.'
                Write-RunLog ("[$Server] " + $why) 'WARN'
                $Result.Errors.Add(@{ Server = $Server; Script = $b.Id; Error = $why }); $sr.Failed += $b.Id
                Set-RunnerProgress ("$Server : " + $b.Title + ' skipped') -Step
                continue
            }
            $install = @($rows | Where-Object { $_.Install -and ($_.Action -eq 'Create' -or $_.Action -eq 'Replace') }).Count -gt 0
            $reuse = @($rows | Where-Object { $_.Action -eq 'Reuse' }).Count -gt 0
            if ($reuse) { $install = $false; Write-RunLog ("[$Server] " + $b.Id + ' : using the latest results already on the server (' + @($rows | Where-Object { $_.Action -eq 'Reuse' })[0].Text + ').') }
            elseif ($b.Objects.Count -gt 0 -and -not $install) { Write-RunLog ("[$Server] " + $b.Id + ' : procedure already there; not installing (tick "Update existing procedures" to replace it).') }
            if ($b.Id -eq 'corpus_checks') { $ok = Invoke-RunnerCorpus ([ref]$conn) $Server $RunDir $Opt $Result }
            else { $ok = Invoke-RunnerScript $conn $b $Server $RunDir $install $Opt $Result $reuse }
            # What this script created, for "Remove after" and for the record.
            foreach ($r in $rows) {
                if ($r.Action -eq 'Create' -and $null -ne $r.Obj) {
                    if ($null -ne (Get-RunnerObjectState $conn $r.Obj)) { $created.Add($r.Obj); $sr.Created += $r.Object }
                }
            }
            if (-not $Opt.ReadOnly) { Save-CleanupState $Server $configBefore $created $Opt }
            if ($ok) { $sr.Ok += $b.Id } else { $sr.Failed += $b.Id }
            Set-RunnerProgress ("$Server : " + $b.Title + ' done') -Step
        }
    } catch {
        if ($_.Exception.Message -eq 'Cancelled by the user.') { Write-RunLog "[$Server] Cancelled by the user. Putting settings back before stopping." 'WARN'; $Result.Cancelled = $true }
        else { Write-RunLog ("[$Server] Stopped: " + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere "[$Server] " $_; $Result.Errors.Add(@{ Server = $Server; Script = '(server)'; Error = $_.Exception.Message }) }
    } finally {
        $failedBefore = $Script:SettingsNotPutBack.Count
        try {
            if ($conn.State -ne 'Open') { $conn.Dispose(); $conn = New-RunnerConnection $Server $Opt }
            if ($null -ne $configBefore -and $Opt.ReadOnly) { Compare-RunnerConfig $conn $configBefore $Server }
            elseif ($null -ne $configBefore) { $sr.SettingsPutBack = @(Restore-RunnerConfig $conn $configBefore $Server) }
            if ($null -ne $plan -and -not $Opt.PlanOnly) {
                # The full record of what this run created: every planned-missing object that exists now.
                $created.Clear(); $sr.Created = @()
                foreach ($r in $plan) { if ($r.Action -eq 'Create' -and $null -ne $r.Obj -and $null -ne (Get-RunnerObjectState $conn $r.Obj)) { $created.Add($r.Obj); $sr.Created += $r.Object } }
            }
            if ($Opt.RemoveAfter -and $created.Count -gt 0) { $sr.Removed = (Remove-RunnerObjects $conn $created $Server).ToArray() }
            elseif ($created.Count -gt 0) { Write-RunLog ("[$Server] Left on the server (created by this run): " + ($sr.Created -join ', ') + '. A later run leaves them in place too; to remove them, use the DROP lines in RUN-IN-SSMS.txt for these objects.') }
            if (-not $Opt.PlanOnly) { Write-RunLog ("[$Server] Finished: " + @($sr.Ok).Count + ' scripts ok, ' + @($sr.Failed).Count + ' failed' + $(if (@($sr.NotApplicable).Count -gt 0) { ', ' + @($sr.NotApplicable).Count + ' not applicable on this platform' } else { '' }) + '.') }
        } catch {
            Write-RunLog ("[$Server] Clean-up step failed: " + $_.Exception.Message + '. Check the server settings by hand.') 'ERROR'
            Write-RunnerErrorWhere "[$Server] Clean-up: " $_
            $Result.Errors.Add(@{ Server = $Server; Script = '(cleanup)'; Error = $_.Exception.Message })
            if ($null -ne $configBefore -and $Script:SettingsNotPutBack.Count -eq $failedBefore) { $Script:SettingsNotPutBack.Add(($Server + ': not checked (the clean-up stopped)')) }
        } finally {
            if ($null -ne $conn) { $conn.Dispose() }
            # The state goes only when this server's settings are back; else the window runs the clean-up again.
            if (-not [string]::IsNullOrEmpty($JobDir) -and $Script:SettingsNotPutBack.Count -eq $failedBefore) { Remove-Item -LiteralPath (Join-Path $JobDir $Script:CleanupStateName) -ErrorAction SilentlyContinue }
        }
    }
}

function ConvertTo-ReportHtml([string] $Text) {
    # Every value goes through this: < > & " ' become entities. Line breaks stay (the cell style is pre-wrap).
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function ConvertTo-ReportMd([string] $Text) {
    # A Markdown table cell: backslash-escape the characters Markdown or a table would read (\ ` * _ [ ] < > | ~ &),
    # then turn each line break into <br> (the only HTML the report puts in a cell).
    $t = [regex]::Replace($Text, '([\\`*_\[\]<>|~&])', '\$1')
    return ($t -replace "`r`n|`r|`n", '<br>')
}

function Get-ReportFaviconTag {
    # The SQLDBA mark as the page's icon, inside the page (a data: address): the page still loads nothing from outside.
    if ([string]::IsNullOrEmpty($BrandFaviconSvg)) { return '' }
    return '<link rel="icon" type="image/svg+xml" href="data:image/svg+xml;base64,' + $BrandFaviconSvg + '">'
}

function Get-ReportValue($Value) {
    # The same text as the CSV: NULL is empty, everything else .ToString() in this computer's culture.
    if ($null -eq $Value -or $Value -is [DBNull]) { return '' }
    return $Value.ToString()
}

function Get-ReportInstanceName([string] $Server) {
    # The heading for one instance. With "Anonymise names" the report says Instance 1, 2, ... (and so does every file:
    # Protect-RunnerText; the key file beside the run folder maps each label back).
    if (-not $Script:Report.Index.ContainsKey($Server)) { $Script:Report.Index[$Server] = $Script:Report.Index.Count + 1 }
    if ($Script:Report.Anonymise) { return 'Instance ' + $Script:Report.Index[$Server] }
    return $Server
}

function Get-ReportPlanSummary([string] $Xml) {
    # A query plan's XML (sp_Blitz QueryPlan, QueryPlanFiltered) in a few words: estimated cost, missing indexes and the
    # plan's own warnings. The XML itself stays in the CSV; on the page it only made every other column unreadable.
    if ($Xml.Trim() -eq '') { return '' }
    $parts = New-Object System.Collections.Generic.List[string]
    $mc = [regex]::Match($Xml, 'StatementSubTreeCost="([0-9.Ee+-]+)"')
    if ($mc.Success) { $d = 0.0; if ([double]::TryParse($mc.Groups[1].Value, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $parts.Add('estimated cost ' + $d.ToString('0.###', [Globalization.CultureInfo]::InvariantCulture)) } }
    $mi = [regex]::Matches($Xml, '<MissingIndexGroup\b').Count
    if ($mi -gt 0) { $parts.Add('missing indexes ' + $mi) }
    $warn = New-Object System.Collections.Generic.List[string]
    foreach ($w in [regex]::Matches($Xml, '<Warnings\b([^>]*?)(?:/>|>(.*?)</Warnings>)', [Text.RegularExpressions.RegexOptions]::Singleline)) {
        foreach ($a in [regex]::Matches($w.Groups[1].Value, '(\w+)="(?:true|1)"')) { if (-not $warn.Contains($a.Groups[1].Value)) { $warn.Add($a.Groups[1].Value) } }
        foreach ($e in [regex]::Matches($w.Groups[2].Value, '<(\w+)')) { if (-not $warn.Contains($e.Groups[1].Value)) { $warn.Add($e.Groups[1].Value) } }
    }
    if ($warn.Count -gt 0) { $parts.Add('warnings: ' + ($warn -join ', ')) }
    if ($parts.Count -eq 0) { return 'plan in the CSV' }
    return ($parts -join '; ')
}

function Get-ReportPlanColumns($Table) {
    # The columns that hold query plan XML: a value that starts with <ShowPlanXML, or a column named like a plan.
    $out = New-Object System.Collections.Generic.List[int]
    for ($i = 0; $i -lt $Table.Columns.Count; $i++) {
        $isPlan = $Table.Columns[$i].ColumnName -match '^(?i)(query_?plan\w*|.*_plan_xml)$'
        if (-not $isPlan) {
            foreach ($r in $Table.Rows) { $v = $r[$i]; if ($v -isnot [DBNull] -and $null -ne $v -and $v.ToString().TrimStart().StartsWith('<ShowPlanXML', [StringComparison]::OrdinalIgnoreCase)) { $isPlan = $true; break } }
        }
        if ($isPlan) { $out.Add($i) }
    }
    return , $out
}

function Add-ReportSection([string] $Server, $Item, [string] $Label, $Table, [string] $CsvRel) {
    # One section per result set, appended to this instance's part files as the run goes (nothing is held in memory).
    if ($null -eq $Script:Report) { return }
    [void](Get-ReportInstanceName $Server)
    $n = $Script:Report.Index[$Server]
    $enc = New-Object Text.UTF8Encoding($false)
    $title = (ConvertFrom-RunnerToken $Item.Title) + ' - ' + $Label + ' (' + $Table.Rows.Count + ' rows)'
    # Query plan columns become one short "Plan summary" column, where the first of them stood (the CSV keeps the XML).
    $planCols = Get-ReportPlanColumns $Table
    $anyPlan = $false
    foreach ($r in $Table.Rows) { foreach ($pc in $planCols) { if ((Get-ReportValue $r[$pc]).Trim() -ne '') { $anyPlan = $true; break } }; if ($anyPlan) { break } }
    $show = New-Object System.Collections.Generic.List[int]; $cols = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $Table.Columns.Count; $i++) {
        if ($planCols.Contains($i)) { if ($anyPlan -and $i -eq $planCols[0]) { $show.Add(-1); $cols.Add('Plan summary') } }
        else { $show.Add($i); $cols.Add($Table.Columns[$i].ColumnName) }
    }
    $h = New-Object IO.StreamWriter((Join-Path $Script:Report.Dir ('s' + $n + '.html')), $true, $enc)
    $m = New-Object IO.StreamWriter((Join-Path $Script:Report.Dir ('s' + $n + '.md')), $true, $enc)
    try {
        $h.NewLine = "`n"; $m.NewLine = "`n"
        $h.WriteLine('<h3>' + (ConvertTo-ReportHtml $title) + '</h3>')
        $m.WriteLine('### ' + (ConvertTo-ReportMd $title)); $m.WriteLine('')
        if (-not $Script:Report.Anonymise -and $CsvRel -ne '') {
            $h.WriteLine('<p class="file">CSV: ' + (ConvertTo-ReportHtml $CsvRel) + '</p>')
            $m.WriteLine('CSV: ' + (ConvertTo-ReportMd $CsvRel)); $m.WriteLine('')
        }
        if ($anyPlan) {
            $pn = (@($planCols | ForEach-Object { $Table.Columns[$_].ColumnName }) -join ', ')
            $pt = 'Query plan XML (' + $pn + ') is left out of this page: the Plan summary column gives the estimated cost, missing indexes and the plan''s warnings. The CSV keeps the full plans.'
            $h.WriteLine('<p class="file">' + (ConvertTo-ReportHtml $pt) + '</p>')
            $m.WriteLine((ConvertTo-ReportMd $pt)); $m.WriteLine('')
        }
        if ($Table.Rows.Count -eq 0 -or $cols.Count -eq 0) {
            $h.WriteLine('<p>No rows.</p>'); $m.WriteLine('No rows.'); $m.WriteLine('')
            return
        }
        $h.WriteLine('<table><thead><tr>' + (($cols | ForEach-Object { '<th>' + (ConvertTo-ReportHtml $_) + '</th>' }) -join '') + '</tr></thead><tbody>')
        $m.WriteLine('| ' + (($cols | ForEach-Object { ConvertTo-ReportMd $_ }) -join ' | ') + ' |')
        $m.WriteLine('|' + ((1..$cols.Count | ForEach-Object { ' --- ' }) -join '|') + '|')
        $k = $cols.Count
        foreach ($r in $Table.Rows) {
            $hv = New-Object Text.StringBuilder
            $mv = New-Object System.Collections.Generic.List[string]
            [void]$hv.Append('<tr>')
            for ($j = 0; $j -lt $k; $j++) {
                $i = $show[$j]
                if ($i -lt 0) {
                    $v = ''
                    foreach ($pc in $planCols) { $pv = Get-ReportValue $r[$pc]; if ($pv.Trim() -ne '') { $v = Get-ReportPlanSummary $pv; break } }
                } else { $v = Get-ReportValue $r[$i] }
                [void]$hv.Append('<td>').Append((ConvertTo-ReportHtml $v)).Append('</td>')
                $mv.Add((ConvertTo-ReportMd $v))
            }
            [void]$hv.Append('</tr>')
            $h.WriteLine($hv.ToString())
            $m.WriteLine('| ' + ($mv -join ' | ') + ' |')
        }
        $h.WriteLine('</tbody></table>')
        $m.WriteLine('')
    } finally { $h.Dispose(); $m.Dispose() }
}

# ---- Documentation pack: a mini report and an as-built per instance, in documentation\ ----
# Sources: sp_triage's own rows and verdicts (Severity as a number), the as-built facts query, sp_Blitz's Server Info
# rows. Nothing here invents a verdict: an area's status is the worst Severity sp_triage gave in it. The SectionID map
# below is the runner's own (sp_triage has no area column): range, area, title, and how rows group into one finding
# ('id' = all rows of the SectionID are one finding, 'name' = each Section name is one finding).
$DocAreas = @('Security', 'Performance', 'Reliability', 'Compliance', 'Cost', 'Blocking')
$DocMap = @(
    @(0, 0, 'Performance', 'Server configuration', 'name'),
    @(1, 1, 'Reliability', 'Database settings', 'name'),
    @(2, 4, 'Performance', 'Memory and CPU', 'name'),
    @(5, 5, 'Reliability', 'Error log entries', 'id'),
    @(7, 7, 'Reliability', 'Failed Agent jobs', 'id'),
    @(8, 8, 'Reliability', 'Databases without a recent backup', 'id'),
    @(9, 9, 'Reliability', 'Recovery point and recovery time', 'id'),
    @(10, 10, 'Performance', 'Disk latency and space', 'id'),
    @(11, 11, 'Reliability', 'Database file space and growth', 'id'),
    @(12, 14, 'Performance', 'Plan cache and workload', 'id'),
    @(15, 15, 'Performance', 'Wait statistics', 'id'),
    @(16, 20, 'Performance', 'Indexes and plans', 'id'),
    @(21, 21, 'Performance', 'Out-of-date statistics', 'id'),
    @(24, 25, 'Compliance', 'Server details and non-default settings', 'name'),
    @(26, 29, 'Security', 'Users and connections', 'id'),
    @(30, 30, 'Cost', 'Database usage', 'id'),
    @(31, 31, 'Compliance', 'Migration assessment', 'id'),
    @(32, 33, 'Reliability', 'Default trace events', 'id'),
    @(34, 37, 'Cost', 'Index compression and index usage', 'id'),
    @(38, 38, 'Blocking', 'Blocking', 'id'),
    @(39, 39, 'Performance', 'Top queries', 'id'),
    @(40, 40, 'Reliability', 'Disk volumes', 'id'),
    @(98, 98, 'Reliability', 'Maintenance', 'id'),
    @(99, 100, 'Performance', 'Workload and I/O', 'id'),
    @(101, 101, 'Security', 'Leaving the door open', 'name'),
    @(102, 102, 'Compliance', 'Deprecated features', 'id'),
    @(103, 105, 'Performance', 'Workload and I/O', 'id'),
    @(106, 109, 'Security', 'Network, endpoints and certificates', 'name'),
    @(110, 113, 'Reliability', 'High availability, Agent history and backup tools', 'name'),
    @(120, 123, 'Performance', 'Performance counters', 'name'),
    @(1000, 1699, 'Security', 'Security checklist', 'name'),
    @(3001, 3003, 'Reliability', 'Core check', 'name'),
    @(3004, 3006, 'Performance', 'Core check', 'name'),
    @(3007, 3007, 'Compliance', 'Core check', 'name'),
    @(3008, 3010, 'Reliability', 'Core check', 'name'),
    @(3011, 3011, 'Security', 'Core check', 'name')
)
# Performance-counter rows (120-123) name their family before ' - '; these families belong to another area.
$DocCounterAreas = @{ 'Blocking' = 'Blocking'; 'Deprecated features' = 'Compliance'; 'Autogrowth / maintenance' = 'Reliability'; 'AG lag' = 'Reliability' }
$DocSeverity = @{ 6 = 'Critical'; 5 = 'Critical'; 4 = 'High'; 3 = 'Warning'; 1 = 'Pass'; 2 = 'N/A' }
$DocRisk = @{
    'Security' = 'access stays wider than it needs to be'
    'Performance' = 'users keep waiting longer than they need to'
    'Reliability' = 'a failure could lose data, or take longer to recover from than planned'
    'Compliance' = 'the server drifts further from supported, documented settings'
    'Cost' = 'the server keeps paying for capacity it does not use'
    'Blocking' = 'sessions keep waiting on each other'
}
$DocHandling = 'SQLDBA.ORG | Commercial in confidence. For the organisation that commissioned this review only; do not pass it on without permission.'
$DocMaxRows = 300

function Get-DocMapEntry([int] $Id, [string] $Section) {
    foreach ($m in $DocMap) {
        if ($Id -ge $m[0] -and $Id -le $m[1]) {
            $area = $m[2]
            if ($Id -ge 120 -and $Id -le 123) {
                $fam = $Section
                $k = $fam.IndexOf(' - ')
                if ($k -gt 0) { $fam = $fam.Substring(0, $k) }
                if ($DocCounterAreas.ContainsKey($fam)) { $area = $DocCounterAreas[$fam] }
            }
            if ($Id -eq 0 -and $Section -eq 'Supported') { $area = 'Compliance' }
            return @{ Area = $area; Title = $m[3]; Group = $m[4] }
        }
    }
    return @{ Area = 'Reliability'; Title = ('sp_triage section ' + $Id); Group = 'id' }
}

function ConvertTo-DocMd([string] $Text) {
    # A Markdown table cell for Confluence: the report's escaping, but a line break becomes "; " (no <br>).
    $t = [regex]::Replace($Text, '([\\`*_\[\]<>|~&])', '\$1')
    return ($t -replace "(`r`n|`r|`n)+", '; ')
}

function Get-DocCell($Row, [string] $Column) {
    if (-not $Row.Table.Columns.Contains($Column)) { return '' }
    return Get-ReportValue $Row[$Column]
}

function Get-DocShort([string] $Text, [int] $Max) {
    $t = ($Text -replace "(`r`n|`r|`n)+", ' ').Trim()
    if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max) + '...' }
    return $t
}

function Get-DocStamp {
    $now = Get-Date
    return @{ Local = $now.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture); Utc = $now.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm', [Globalization.CultureInfo]::InvariantCulture) + 'Z' }
}

function New-DocWriter([string] $Path) {
    $w = New-Object IO.StreamWriter($Path, $false, (New-Object Text.UTF8Encoding($false)))
    $w.NewLine = "`n"
    return $w
}

function Write-DocHtmlHead($H, [string] $Title) {
    $style = 'body{font-family:Segoe UI,Arial,sans-serif;font-size:13px;color:#1b1f1e;margin:16px 16px 48px 16px}h2{font-size:18px;border-bottom:2px solid #15703F;padding-bottom:3px;margin-top:24px}h3{font-size:15px;margin-top:22px}h4{font-size:13px;margin:14px 0 4px 0}table{border-collapse:collapse;margin:6px 0 12px 0}th,td{border:1px solid #c8d0cc;padding:3px 6px;text-align:left;vertical-align:top;white-space:pre-wrap;overflow-wrap:break-word}th{background:#e8f2ec}p.meta{color:#4a5550}p.note{background:#fff6e0;border:1px solid #e0c070;padding:6px}p.hl{font-size:11px;color:#4a5550;border:1px solid #c8d0cc;padding:4px 6px}div.pf{display:none}td.RED{background:#f6d5d2}td.AMBER{background:#fbe8c4}td.GREEN{background:#d6ecdc}@media print{div.pf{display:block;position:fixed;bottom:0;left:0;right:0;font-size:9px;color:#4a5550;border-top:1px solid #c8d0cc;background:#fff;padding:2px 16px}}'
    $H.WriteLine('<!DOCTYPE html>')
    $H.WriteLine('<html lang="en"><head><meta charset="utf-8"><title>' + (ConvertTo-ReportHtml $Title) + '</title>' + (Get-ReportFaviconTag) + '<style>' + $style + '</style></head><body>')
    $H.WriteLine('<div class="pf">' + (ConvertTo-ReportHtml $DocHandling) + '</div>')
    $H.WriteLine('<p class="hl">' + (ConvertTo-ReportHtml $DocHandling) + '</p>')
}

function Write-DocBoth($H, $M, [string] $Kind, [string] $Text) {
    # One block in both files. Kind: h2 h3 h4 p note meta.
    switch ($Kind) {
        'h2' { $H.WriteLine('<h2>' + (ConvertTo-ReportHtml $Text) + '</h2>'); $M.WriteLine('## ' + (ConvertTo-DocMd $Text)) }
        'h3' { $H.WriteLine('<h3>' + (ConvertTo-ReportHtml $Text) + '</h3>'); $M.WriteLine('### ' + (ConvertTo-DocMd $Text)) }
        'h4' { $H.WriteLine('<h4>' + (ConvertTo-ReportHtml $Text) + '</h4>'); $M.WriteLine('#### ' + (ConvertTo-DocMd $Text)) }
        'note' { $H.WriteLine('<p class="note">' + (ConvertTo-ReportHtml $Text) + '</p>'); $M.WriteLine('> ' + (ConvertTo-DocMd $Text)) }
        'meta' { $H.WriteLine('<p class="meta">' + (ConvertTo-ReportHtml $Text) + '</p>'); $M.WriteLine((ConvertTo-DocMd $Text)) }
        default { $H.WriteLine('<p>' + (ConvertTo-ReportHtml $Text) + '</p>'); $M.WriteLine((ConvertTo-DocMd $Text)) }
    }
    $M.WriteLine('')
}

function Write-DocTable($H, $M, [string[]] $Headers, $Rows, [int] $StatusColumn = -1) {
    # Rows: a list of string arrays. StatusColumn: the column whose RED/AMBER/GREEN word also colours its HTML cell.
    $H.WriteLine('<table><thead><tr>' + (($Headers | ForEach-Object { '<th>' + (ConvertTo-ReportHtml $_) + '</th>' }) -join '') + '</tr></thead><tbody>')
    $M.WriteLine('| ' + (($Headers | ForEach-Object { ConvertTo-DocMd $_ }) -join ' | ') + ' |')
    $M.WriteLine('|' + ((1..$Headers.Count | ForEach-Object { ' --- ' }) -join '|') + '|')
    foreach ($r in $Rows) {
        $hb = New-Object Text.StringBuilder
        [void]$hb.Append('<tr>')
        $mc = New-Object System.Collections.Generic.List[string]
        for ($i = 0; $i -lt $Headers.Count; $i++) {
            $v = ''
            if ($i -lt $r.Count -and $null -ne $r[$i]) { $v = [string]$r[$i] }
            $cls = ''
            if ($i -eq $StatusColumn) { foreach ($c in 'RED', 'AMBER', 'GREEN') { if ($v.StartsWith($c)) { $cls = ' class="' + $c + '"' } } }
            [void]$hb.Append('<td' + $cls + '>').Append((ConvertTo-ReportHtml $v)).Append('</td>')
            $mc.Add((ConvertTo-DocMd $v))
        }
        [void]$hb.Append('</tr>')
        $H.WriteLine($hb.ToString())
        $M.WriteLine('| ' + ($mc -join ' | ') + ' |')
    }
    $H.WriteLine('</tbody></table>')
    $M.WriteLine('')
}

function Write-DocEnd($H, $M) {
    $H.WriteLine('<p class="hl">' + (ConvertTo-ReportHtml $DocHandling) + '</p></body></html>')
    $M.WriteLine((ConvertTo-DocMd $DocHandling))
}

function Save-DocSource([string] $Server, $Item, $Table, [string] $CsvRel) {
    # Keeps the result sets the documentation needs until this server's run ends.
    if ($null -eq $Script:Docs) { return }
    if (@('SQLDBA.ORG.sp_triage', 'sp_Blitz', 'asbuilt_facts') -notcontains $Item.Id) { return }
    if (-not $Script:Docs.Pending.ContainsKey($Server)) { $Script:Docs.Pending[$Server] = @{} }
    $Script:Docs.Pending[$Server][$Item.Id] = @{ Table = $Table; Csv = $CsvRel }
}

function Get-DocFindings($Table) {
    # sp_triage rows grouped into findings, with each area's worst Severity. Severity is NVARCHAR(5): read as a number.
    $res = @{ Groups = (New-Object System.Collections.Generic.List[object]); Areas = @{}; NotChecked = (New-Object System.Collections.Generic.List[object]); Rated = 0 }
    foreach ($a in $DocAreas) { $res.Areas[$a] = @{ Worst = 0; Rows = 0; Rated = 0; Findings = 0 } }
    if ($null -eq $Table -or -not $Table.Columns.Contains('Severity') -or -not $Table.Columns.Contains('SectionID')) { return $res }
    $byKey = New-Object Collections.Hashtable ([StringComparer]::Ordinal)
    $seq = 0
    foreach ($r in $Table.Rows) {
        $seq++
        $idv = $r['SectionID']
        if ($null -eq $idv -or $idv -is [DBNull]) { continue }
        $id = 0
        if (-not [int]::TryParse([string]$idv, [ref]$id)) { continue }
        $section = Get-DocCell $r 'Section'
        $sv = -1
        $svText = (Get-DocCell $r 'Severity').Trim()
        if ($svText -ne '' -and -not [int]::TryParse($svText, [ref]$sv)) { $sv = -1 }
        $map = Get-DocMapEntry $id $section
        $res.Areas[$map.Area].Rows++
        if ($sv -eq 8 -or $sv -eq 0) {
            $sum = Get-DocCell $r 'Summary'
            $title = $map.Title
            if ($id -eq 0 -and $section -eq 'Could not run') {
                $mt = [regex]::Match($sum, 'could not run:\s*([^,]+)')
                $title = 'sp_triage step ' + $(if ($mt.Success) { $mt.Groups[1].Value.Trim() } else { '(unnamed)' })
            } elseif ($id -eq 0 -and $section -eq 'Anonymise failed') { $title = 'sp_triage anonymising' }
            $res.NotChecked.Add(@{ Id = $id; Section = $section; Severity = $sv; Summary = $sum; Title = $title; Step = ($title -ne $map.Title) })
            continue
        }
        if ($sv -lt 1 -or $sv -eq 7) { continue }
        $res.Areas[$map.Area].Rated++
        if ($sv -eq 2) { continue }
        if ($sv -gt $res.Areas[$map.Area].Worst) { $res.Areas[$map.Area].Worst = $sv }
        if ($sv -lt 3) { continue }
        $res.Rated++
        $name = $map.Title
        $anonName = $map.Title
        if ($map.Group -eq 'name') {
            $name = $section
            # The anonymised name drops any "[...]" part, where sp_triage puts database and object names.
            $anonName = ([regex]::Replace($section, '\s*\[[^\]]*\]', '')).Trim()
            if ($anonName -eq '') { $anonName = $map.Title }
            # A core check's "[SQLT-...; public equivalent ...]" tag is a cross-reference, not part of its name.
            if ($id -ge 3001 -and $id -le 3011) { $name = $anonName }
        }
        $key = [string]$id + '|' + $(if ($map.Group -eq 'name') { $section } else { '' })
        if (-not $byKey.ContainsKey($key)) {
            $g = @{ Id = $id; Name = $name; AnonName = $anonName; Area = $map.Area; Worst = $sv; Rows = 0; Hours = [decimal]0; HasHours = $false; First = $seq; Summary = ''; Details = '' }
            $byKey[$key] = $g
            $res.Groups.Add($g)
        }
        $g = $byKey[$key]
        $g.Rows++
        if ($Table.Columns.Contains('HoursToResolveWithTesting')) {
            # MONEY NULL: the DataTable holds a decimal (or DBNull); no culture-dependent parsing.
            $hv = $r['HoursToResolveWithTesting']
            if ($null -ne $hv -and $hv -isnot [DBNull]) { $hd = [decimal]$hv; $g.Hours += $hd; if ($hd -gt 0) { $g.HasHours = $true } }
        }
        if ($sv -gt $g.Worst -or $g.Summary -eq '') {
            if ($sv -gt $g.Worst) { $g.Worst = $sv }
            $g.Summary = Get-DocCell $r 'Summary'; $g.Details = Get-DocCell $r 'Details'
        }
    }
    foreach ($g in $res.Groups) { $res.Areas[$g.Area].Findings++ }
    return $res
}

function Get-DocStatus([int] $Worst) {
    if ($Worst -ge 4) { return 'RED' }
    if ($Worst -eq 3) { return 'AMBER' }
    if ($Worst -eq 1) { return 'GREEN' }
    return ''
}

function Write-ServerSummary([string] $Dir, [string] $Server, $Sr, $Src, $Opt, [string] $Base) {
    # The mini report: header, verdict, six-area scorecard, at most 7 findings, Not checked, pointer to the as-built.
    $anon = [bool]$Opt.Anonymise
    $name = Get-ReportInstanceName $Server
    $tri = $Src['SQLDBA.ORG.sp_triage']
    # A DataTable passed through $( ) or a pipeline unrolls into its rows: hand it over as a plain variable.
    $triTable = $null
    if ($null -ne $tri) { $triTable = $tri.Table }
    $f = Get-DocFindings $triTable
    $st = Get-DocStamp
    $H = New-DocWriter (Join-Path $Dir ($Base + '.html'))
    $M = New-DocWriter (Join-Path $Dir ($Base + '.md'))
    try {
        Write-DocHtmlHead $H ('Health summary: ' + $name)
        $M.WriteLine((ConvertTo-DocMd $DocHandling)); $M.WriteLine('')
        Write-DocBoth $H $M 'h2' ('Health summary: ' + $name)
        Write-DocTable $H $M @('Item', 'Value') @(
            , @('Prepared for', '')
            , @('Instance', $name)
            , @('SQL Server version', $(if ($anon) { '' } else { [string]$Sr.Version }))
            , @('As of', ($st.Local + ' (this computer''s time); ' + $st.Utc))
            , @('Prepared with', ('sp_triage runner ' + $RunnerVersion + ', scripts from ' + $BundleSource))
        )
        if ($anon) { Write-DocBoth $H $M 'note' 'Anonymise names was on: this summary shows only areas, check names, severities, counts and hours. The as-built for this instance is not anonymised.' }
        $areaRows = New-Object System.Collections.Generic.List[object]
        $worstAll = 0
        foreach ($a in $DocAreas) {
            $ar = $f.Areas[$a]
            $stat = Get-DocStatus $ar.Worst
            if ($ar.Worst -gt $worstAll) { $worstAll = $ar.Worst }
            $word = ''
            if ($null -eq $tri) { $word = 'Not checked (sp_triage did not run)' }
            elseif ($stat -ne '') { $word = $stat + ' (' + $DocSeverity[$ar.Worst] + ')' }
            elseif ($ar.Rows -gt 0) { $word = 'No verdict (sp_triage lists data here but rates none)' }
            else { $word = 'Not covered by this run' }
            $worstName = ''
            foreach ($g in ($f.Groups | Where-Object { $_.Area -eq $a } | Sort-Object @{ Expression = { $_.Worst }; Descending = $true }, @{ Expression = { $_.First } })) {
                $worstName = $(if ($anon) { $g.AnonName } else { $g.Name }); break
            }
            $areaRows.Add([string[]]@($a, $word, (Get-DocShort $worstName 120), [string]$ar.Findings))
        }
        # Findings: worst Severity first, core checks (3001-3011) next, then fewest hours (no hours last), then sp_triage's order.
        $sorted = @($f.Groups | Sort-Object @{ Expression = { $_.Worst }; Descending = $true }, @{ Expression = { if ($_.Id -ge 3001 -and $_.Id -le 3011) { 0 } else { 1 } } }, @{ Expression = { if ($_.HasHours) { 0 } else { 1 } } }, @{ Expression = { $_.Hours } }, @{ Expression = { $_.First } })
        Write-DocBoth $H $M 'h3' 'Verdict'
        if ($null -ne $tri) {
            $overall = Get-DocStatus $worstAll
            if ($overall -eq '') { $v = 'Overall: no verdict. sp_triage rated no row on this instance.' }
            else { $v = 'Overall: ' + $overall + ' (' + $DocSeverity[$worstAll] + '). ' }
            if ($sorted.Count -gt 0) {
                $top = @($sorted | Select-Object -First 3 | ForEach-Object { if ($anon) { $_.AnonName } else { $_.Name } } | ForEach-Object { Get-DocShort $_ 80 })
                $v += 'The biggest risks: ' + ($top -join '; ') + '. '
                $redAreas = @($DocAreas | Where-Object { $f.Areas[$_].Worst -ge 4 })
                if ($redAreas.Count -eq 0) { $redAreas = @($DocAreas | Where-Object { $f.Areas[$_].Worst -eq 3 }) }
                if ($redAreas.Count -gt 0) { $v += 'If nothing changes: ' + (($redAreas | ForEach-Object { $DocRisk[$_] }) -join '; ') + '.' }
            } elseif ($overall -eq 'GREEN') { $v += 'sp_triage found nothing at Warning or above.' }
            Write-DocBoth $H $M 'p' $v
        } else { Write-DocBoth $H $M 'p' 'Overall: no verdict. sp_triage did not run on this instance.' }
        if ($Script:Docs.Result.Cancelled) { Write-DocBoth $H $M 'note' 'The run was cancelled; this summary holds only what finished before that.' }
        Write-DocBoth $H $M 'h3' 'Areas'
        Write-DocTable $H $M @('Area', 'Status', 'Worst finding', 'Findings') $areaRows 1
        Write-DocBoth $H $M 'h3' 'Top findings'
        if ($null -eq $tri) { Write-DocBoth $H $M 'p' 'No findings: sp_triage did not run on this instance.' }
        elseif ($sorted.Count -eq 0) { Write-DocBoth $H $M 'p' 'No finding at Warning or above.' }
        else {
            $rows = New-Object System.Collections.Generic.List[object]
            $n = 0
            foreach ($g in ($sorted | Select-Object -First 7)) {
                $n++
                $hours = ''
                if ($g.HasHours) { $hours = $g.Hours.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture) }
                $sev = (Get-DocStatus $g.Worst) + ' (' + $DocSeverity[$g.Worst] + ')'
                if ($anon) { $rows.Add([string[]]@([string]$n, (Get-DocShort $g.AnonName 120), $g.Area, $sev, [string]$g.Rows, $hours, '', '')) }
                else {
                    $says = Get-DocShort $g.Summary 300
                    if ($g.Details -ne '') { $says += ' | ' + (Get-DocShort $g.Details 200) }
                    $rows.Add([string[]]@([string]$n, (Get-DocShort $g.Name 120), $g.Area, $sev, [string]$g.Rows, $says, $hours, '', ''))
                }
            }
            if ($anon) { Write-DocTable $H $M @('#', 'Finding', 'Area', 'Severity', 'Rows', 'Effort (h)', 'Owner', 'Date') $rows 3 }
            else { Write-DocTable $H $M @('#', 'Finding', 'Area', 'Severity', 'Rows', 'What sp_triage says (worst row)', 'Effort (h)', 'Owner', 'Date') $rows 3 }
            Write-DocBoth $H $M 'meta' 'Effort is sp_triage''s own estimate (HoursToResolveWithTesting, summed over the finding''s rows). Owner and Date are for you to fill in.'
            if ($sorted.Count -gt 7) {
                $rest = @($sorted | Select-Object -Skip 7)
                $restRows = 0; foreach ($g in $rest) { $restRows += $g.Rows }
                Write-DocBoth $H $M 'p' ([string]$rest.Count + ' more findings at Warning or above (' + $restRows + ' rows): see the sp_triage CSV.')
            }
        }
        $bl = $Src['sp_Blitz']
        if ($null -ne $bl -and $bl.Table.Columns.Contains('Priority')) {
            $nb = 0
            foreach ($r in $bl.Table.Rows) { $p = 0; if ([int]::TryParse((Get-DocCell $r 'Priority'), [ref]$p) -and $p -ge 1 -and $p -le 50) { $nb++ } }
            Write-DocBoth $H $M 'p' ('sp_Blitz also lists ' + $nb + ' rows at its priority 1-50 (its own scale, not mixed into the findings above): see the sp_Blitz CSV.')
        }
        Write-DocBoth $H $M 'h3' 'Not checked'
        $nc = New-Object System.Collections.Generic.List[object]
        if (-not $Sr.Connected) { $nc.Add([string[]]@('Whole instance', 'The runner could not connect. See run.log.')) }
        foreach ($na in @($Sr.NotApplicable | Where-Object { $_ })) { $nc.Add([string[]]@($na, ('Not applicable on ' + (Get-RunnerEngineName ([int]$Sr.EngineEdition)) + ': not run.'))) }
        $triErr = $false
        foreach ($e in @($Script:Docs.Result.Errors | Where-Object { $_.Server -eq $Server })) {
            if ([string]$e.Script -like '*sp_triage*') { $triErr = $true }
            $why = 'did not run or did not finish. See run.log.'
            if (-not $anon) { $why = Get-DocShort $e.Error 300 }
            $nc.Add([string[]]@((ConvertFrom-RunnerToken $e.Script), $why))
        }
        if ($Sr.Connected -and $null -eq $tri -and -not $triErr) { $nc.Add([string[]]@('sp_triage', 'did not run on this instance (not selected, or skipped). See run.log.')) }
        foreach ($x in $f.NotChecked) {
            $what = $x.Title
            if (-not $anon -and -not $x.Step) { $what = $x.Section }
            $why = 'sp_triage could not run this check (Severity 8).'
            if ($x.Step) { $why = 'sp_triage could not run this step (Severity 8).' }
            if ($x.Severity -eq 0) { $why = 'sp_triage skipped this read (Severity 0).' }
            if (-not $anon -and $x.Summary -ne '') { $why += ' sp_triage says: ' + (Get-DocShort $x.Summary 200) }
            $nc.Add([string[]]@((Get-DocShort $what 120), $why))
        }
        $fa = $Src['asbuilt_facts']
        if ($null -ne $fa -and $fa.Table.Columns.Contains('Status')) {
            $nf = 0; $no = 0
            foreach ($r in $fa.Table.Rows) {
                $s = Get-DocCell $r 'Status'
                if ($s.StartsWith('Not collected (outside SQL Server')) { $no++ } elseif ($s.StartsWith('Not collected')) { $nf++ }
            }
            if ($nf -gt 0) { $nc.Add([string[]]@('As-built facts', ('Facts not collected (permission, version, or not visible to SQL queries): ' + $nf + '. The as-built lists each with its reason.'))) }
            if ($no -gt 0) { $nc.Add([string[]]@('Outside SQL Server', ('Host facts SQL Server cannot see (CPU model, page file, disk block size, patches, firewall): ' + $no + '. The as-built lists them for filling in by hand.'))) }
        } elseif ($Sr.Connected) { $nc.Add([string[]]@('As-built facts', 'The facts query did not run, so the as-built has only sp_triage and sp_Blitz rows.')) }
        if ($nc.Count -eq 0) { Write-DocBoth $H $M 'p' 'Everything the selected scripts cover was checked.' }
        else { Write-DocTable $H $M @('What', 'Why') $nc }
        if ($anon) { Write-DocBoth $H $M 'meta' 'Full configuration: see the as-built for this instance (named, not anonymised).' }
        else { Write-DocBoth $H $M 'meta' ('Full configuration: see the as-built for this instance, ' + $Script:Docs.AsBuiltName[$Server] + '.') }
        Write-DocEnd $H $M
    } finally { $H.Dispose(); $M.Dispose() }
    return (Get-DocStatus $worstAll)
}

function Write-DocFactsPart($H, $M, $Rows, [string] $CsvRel) {
    # One part of the as-built: a Setting | Value table for one item, else one row per item and one column per key.
    $items = New-Object System.Collections.Generic.List[string]
    $keys = New-Object System.Collections.Generic.List[string]
    $cells = New-Object Collections.Hashtable ([StringComparer]::Ordinal)
    $sources = New-Object System.Collections.Generic.List[string]
    foreach ($r in $Rows) {
        $it = Get-DocCell $r 'Item'; $k = Get-DocCell $r 'Key'; $st = Get-DocCell $r 'Status'; $v = Get-DocCell $r 'Value'
        if ($st -ne '' -and $st -ne 'Collected') { $v = $st }
        if (-not $items.Contains($it)) { $items.Add($it) }
        if (-not $keys.Contains($k)) { $keys.Add($k) }
        $cells[$it + [char]1 + $k] = $v
        $s = Get-DocCell $r 'Source'
        if ($s -ne '' -and -not $sources.Contains($s)) { $sources.Add($s) }
    }
    if ($items.Count -eq 1 -and (($items[0] -eq '(all)') -or ($keys.Count -eq 1 -and $keys[0] -eq '-'))) {
        Write-DocBoth $H $M 'p' $cells[$items[0] + [char]1 + $keys[0]]
        return
    }
    $rows = New-Object System.Collections.Generic.List[object]
    # A Setting | Value table only for a server-level part; a list of one login or one database keeps its Name column.
    # (The fixed item names below are the server-level ones asbuilt-facts.sql writes.)
    if ($items.Count -eq 1 -and @('Server', 'Instance', 'This collection', 'This instance', 'Runner connection', 'msdb', 'tempdb', '(none)') -ccontains $items[0]) {
        foreach ($k in $keys) { $rows.Add([string[]]@($k, $cells[$items[0] + [char]1 + $k])) }
        Write-DocTable $H $M @('Setting', 'Value') $rows
    } else {
        $n = 0
        foreach ($it in $items) {
            $n++
            if ($n -gt $DocMaxRows) { break }
            $line = New-Object System.Collections.Generic.List[string]
            $line.Add($it)
            foreach ($k in $keys) { $line.Add([string]$cells[$it + [char]1 + $k]) }
            $rows.Add($line.ToArray())
        }
        $head = New-Object System.Collections.Generic.List[string]
        $head.Add('Name'); foreach ($k in $keys) { $head.Add($k) }
        Write-DocTable $H $M $head.ToArray() $rows
        if ($items.Count -gt $DocMaxRows) { Write-DocBoth $H $M 'meta' ([string]($items.Count - $DocMaxRows) + ' more rows: see ' + $CsvRel + '.') }
    }
    if ($sources.Count -gt 0) { Write-DocBoth $H $M 'meta' ('Source: ' + ($sources -join '; ') + '.') }
}

function Write-ServerAsBuilt([string] $Dir, [string] $Server, $Sr, $Src, [string] $Base) {
    # The as-built: the facts query section by section, then sp_triage's own verdicts and sp_Blitz's Server Info rows.
    # Always written with real names (it is the client's own record); the summary is the shareable page.
    $st = Get-DocStamp
    $H = New-DocWriter (Join-Path $Dir ($Base + '.html'))
    $M = New-DocWriter (Join-Path $Dir ($Base + '.md'))
    try {
        Write-DocHtmlHead $H ('As-built: ' + $Server)
        $M.WriteLine((ConvertTo-DocMd $DocHandling)); $M.WriteLine('')
        Write-DocBoth $H $M 'h2' ('As-built: ' + $Server)
        Write-DocTable $H $M @('Item', 'Value') @(
            , @('Instance', $Server)
            , @('SQL Server version', [string]$Sr.Version)
            , @('As of', ($st.Local + ' (this computer''s time); ' + $st.Utc))
            , @('Prepared with', ('sp_triage runner ' + $RunnerVersion + ', scripts from ' + $BundleSource))
        )
        if ($Script:Docs.Anonymise) { Write-DocBoth $H $M 'note' 'This as-built is NOT anonymised: it names servers, databases, logins and files. Anonymise names covers the health summary only.' }
        $fa = $Src['asbuilt_facts']
        if ($null -eq $fa -or -not $fa.Table.Columns.Contains('Section')) {
            Write-DocBoth $H $M 'note' 'The as-built facts query did not run on this instance (it was not selected, or it failed: see run.log). Only the sp_triage and sp_Blitz sections follow.'
        } else {
            # Without sysadmin, catalog views show only what the login may see: lists can be short without an error.
            foreach ($r in $fa.Table.Rows) {
                if ((Get-DocCell $r 'Section') -eq '00 Collector' -and (Get-DocCell $r 'Key') -eq 'sysadmin' -and (Get-DocCell $r 'Value') -eq 'no') {
                    Write-DocBoth $H $M 'note' 'Collected without sysadmin: lists of logins, databases, permissions and files show only what this login can see, and a part it cannot read says "Not collected".'
                    break
                }
            }
            $sec = ''; $part = ''
            $buf = New-Object System.Collections.Generic.List[object]
            foreach ($r in $fa.Table.Rows) {
                $s = Get-DocCell $r 'Section'; $p = Get-DocCell $r 'Part'
                if ($s -ne $sec -or $p -ne $part) {
                    if ($buf.Count -gt 0) { Write-DocFactsPart $H $M $buf $fa.Csv; $buf.Clear() }
                    if ($s -ne $sec) { Write-DocBoth $H $M 'h3' ($s -replace '^(\d\d) ', '$1. '); $sec = $s }
                    Write-DocBoth $H $M 'h4' $p; $part = $p
                }
                $buf.Add($r)
            }
            if ($buf.Count -gt 0) { Write-DocFactsPart $H $M $buf $fa.Csv }
        }
        Write-DocBoth $H $M 'h3' 'sp_triage''s own verdicts'
        $tri = $Src['SQLDBA.ORG.sp_triage']
        if ($null -eq $tri -or -not $tri.Table.Columns.Contains('SectionID')) { Write-DocBoth $H $M 'p' 'sp_triage did not return a result on this instance.' }
        else {
            $keep = @(0, 1, 8, 9, 10, 11, 24, 25, 40, 98, 106, 107, 108, 109)
            $rows = New-Object System.Collections.Generic.List[object]
            $total = 0
            foreach ($r in $tri.Table.Rows) {
                $id = 0
                if (-not [int]::TryParse((Get-DocCell $r 'SectionID'), [ref]$id)) { continue }
                if ($keep -notcontains $id -and -not ($id -ge 3001 -and $id -le 3011)) { continue }
                $total++
                if ($rows.Count -ge $DocMaxRows) { continue }
                $sv = 0; $word = ''
                if ([int]::TryParse((Get-DocCell $r 'Severity').Trim(), [ref]$sv) -and $DocSeverity.ContainsKey($sv)) { $word = $DocSeverity[$sv] }
                elseif ($sv -eq 8) { $word = 'Could not run' }
                $rows.Add([string[]]@([string]$id, (Get-DocCell $r 'Section'), $word, (Get-DocCell $r 'Summary'), (Get-DocCell $r 'Details')))
            }
            Write-DocBoth $H $M 'meta' 'sp_triage sections 0, 1, 8-11, 24, 25, 40, 98, 106-109 and the core checks 3001-3011, with sp_triage''s own severity. No second baseline is applied.'
            Write-DocTable $H $M @('Section ID', 'Section', 'Severity', 'Summary', 'Details') $rows
            if ($total -gt $DocMaxRows) { Write-DocBoth $H $M 'meta' ([string]($total - $DocMaxRows) + ' more rows: see ' + $tri.Csv + '.') }
        }
        Write-DocBoth $H $M 'h3' 'sp_Blitz server information'
        $bl = $Src['sp_Blitz']
        if ($null -eq $bl -or -not $bl.Table.Columns.Contains('FindingsGroup')) { Write-DocBoth $H $M 'p' 'sp_Blitz did not return a result on this instance.' }
        else {
            $rows = New-Object System.Collections.Generic.List[object]
            foreach ($r in $bl.Table.Rows) {
                if ((Get-DocCell $r 'FindingsGroup') -ne 'Server Info') { continue }
                if ($rows.Count -ge $DocMaxRows) { break }
                $rows.Add([string[]]@((Get-DocCell $r 'Finding'), (Get-DocCell $r 'DatabaseName'), (Get-DocCell $r 'Details')))
            }
            if ($rows.Count -eq 0) { Write-DocBoth $H $M 'p' 'sp_Blitz returned no Server Info rows.' }
            else { Write-DocTable $H $M @('Finding', 'Database', 'Details') $rows }
        }
        Write-DocEnd $H $M
    } finally { $H.Dispose(); $M.Dispose() }
}

function Write-ServerDocs([string] $Server, $Result, $Opt) {
    # Called after each server's run: writes its two files and frees the held result sets.
    if ($null -eq $Script:Docs) { return }
    $sr = $null
    foreach ($x in $Result.Servers) { if ($x.Server -eq $Server) { $sr = $x } }
    $src = @{}
    if ($Script:Docs.Pending.ContainsKey($Server)) { $src = $Script:Docs.Pending[$Server] }
    try {
        if ($null -eq $sr -or -not $sr.Connected) { $Script:Docs.Done.Add(@{ Server = $Server; Status = 'Could not connect'; Summary = ''; AsBuilt = '' }); return }
        $name = Get-ReportInstanceName $Server
        $nn = $Script:Report.Index[$Server].ToString('00')
        $safe = Get-SafeFileName $Server
        $sumBase = $nn + '-' + $(if ($Script:Docs.Anonymise) { 'instance' } else { $safe }) + '-summary'
        $abBase = $nn + '-' + $(if ($Script:Docs.Anonymise) { 'instance' } else { $safe }) + '-asbuilt'
        $Script:Docs.AsBuiltName[$Server] = $abBase + '.html'
        if (-not (Test-Path -LiteralPath $Script:Docs.Dir)) { [void](New-Item -ItemType Directory -Path $Script:Docs.Dir) }
        $status = Write-ServerSummary $Script:Docs.Dir $Server $sr $src $Opt $sumBase
        Write-ServerAsBuilt $Script:Docs.Dir $Server $sr $src $abBase
        if ($status -eq '') { $status = 'No verdict' }
        $Script:Docs.Done.Add(@{ Server = $Server; Name = $name; Status = $status; Summary = $sumBase; AsBuilt = $abBase })
        Write-RunLog ("[$Server] Documentation: documentation\" + $sumBase + '.html/.md and ' + $abBase + '.html/.md')
    } finally { [void]$Script:Docs.Pending.Remove($Server) }
}

function Write-DocIndex([string] $RunDir) {
    # documentation\index.html/.md: one row per instance.
    if ($null -eq $Script:Docs -or $Script:Docs.Done.Count -eq 0) { return }
    if (-not (Test-Path -LiteralPath $Script:Docs.Dir)) { [void](New-Item -ItemType Directory -Path $Script:Docs.Dir) }
    $anon = $Script:Docs.Anonymise
    $st = Get-DocStamp
    $H = New-DocWriter (Join-Path $Script:Docs.Dir 'index.html')
    $M = New-DocWriter (Join-Path $Script:Docs.Dir 'index.md')
    try {
        Write-DocHtmlHead $H 'SQL Server documentation pack'
        $M.WriteLine((ConvertTo-DocMd $DocHandling)); $M.WriteLine('')
        Write-DocBoth $H $M 'h2' 'SQL Server documentation pack'
        Write-DocBoth $H $M 'meta' ('Prepared ' + $st.Local + ' (this computer''s time; ' + $st.Utc + ') with sp_triage runner ' + $RunnerVersion + ', scripts from ' + $BundleSource + '. Each instance has a health summary (to share) and an as-built (its full configuration record).')
        $rows = New-Object System.Collections.Generic.List[object]
        $n = 0
        foreach ($d in $Script:Docs.Done) {
            $n++
            $inst = $d.Server
            if ($anon) { $inst = Get-ReportInstanceName $d.Server }
            $sum = ''; $ab = ''
            if ($d.Summary -ne '') { $sum = $d.Summary + '.html' }
            if ($d.AsBuilt -ne '') { $ab = $d.AsBuilt + '.html'; if ($anon) { $ab = '(named, not listed: Anonymise names was on)' } }
            $rows.Add([string[]]@([string]$n, $inst, $d.Status, $sum, $ab))
        }
        Write-DocTable $H $M @('#', 'Instance', 'Overall', 'Health summary', 'As-built') $rows 2
        Write-DocBoth $H $M 'meta' 'Overall is the worst severity sp_triage gave on the instance: RED = High or Critical, AMBER = Warning, GREEN = only Pass. Every file has a .md twin for pasting into a wiki page.'
        if ($anon) { Write-DocBoth $H $M 'note' 'Anonymise names was on: the health summaries are anonymised. The as-built files in this folder are NOT anonymised; read them before you share any.' }
        Write-DocEnd $H $M
    } finally { $H.Dispose(); $M.Dispose() }
}

function Write-RunReport([string] $RunDir, $Result, $Opt, $Items, [string] $Stamp, [int] $Exit) {
    # report.html (self-contained: one inline style block, no scripts, no links out) and report.md, for pasting
    # into a wiki page. One section per instance, then one per script result set, every value escaped, every
    # cell in full.
    if ($null -eq $Script:Report) { return }
    $enc = New-Object Text.UTF8Encoding($false)
    $when = [datetime]::ParseExact($Stamp.Substring(0, 15), 'yyyyMMdd_HHmmss', [Globalization.CultureInfo]::InvariantCulture).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    $scripts = ($Items | ForEach-Object { ConvertFrom-RunnerToken $_.Title }) -join ', '
    $meta = 'Run ' + $when + ' (this computer''s time). sp_triage runner ' + $RunnerVersion + ', scripts from ' + $BundleSource + '. Scripts: ' + $scripts + '.'
    $anonNote = 'Anonymise names was ON: the bundled sp_triage ran with @Anonymise = 1 on ' + $Script:AnonRan + ' instance(s) (its rows show server, database, login, file and IP names as tokens), and this report names instances Instance 1, 2, ... The other scripts'' results can still contain real names: read them before you share this page.'
    if ($Script:AnonRan -eq 0) { $anonNote = 'Anonymise names was ON, but sp_triage did not run anonymised on any instance (see run.log). This report names instances Instance 1, 2, ... The other scripts'' results can contain real names: read them before you share this page.' }
    $state = 'Finished.'
    if ($Result.Cancelled) { $state = 'The run was cancelled; the report holds what finished.' }
    elseif ($Exit -ne 0) { $state = 'Finished with errors (exit code ' + $Exit + ').' }
    $style = 'body{font-family:Segoe UI,Arial,sans-serif;font-size:13px;color:#1b1f1e;margin:16px}h1{font-size:20px}h2{font-size:17px;border-bottom:2px solid #15703F;padding-bottom:3px;margin-top:28px}h3{font-size:14px;margin-top:18px}table{border-collapse:collapse;margin:6px 0 14px 0}th,td{border:1px solid #c8d0cc;padding:3px 6px;text-align:left;vertical-align:top;white-space:pre-wrap;word-break:break-word}th{background:#e8f2ec}p.meta,p.file{color:#4a5550}p.note{background:#fff6e0;border:1px solid #e0c070;padding:6px}'
    $h = New-Object IO.StreamWriter((Join-Path $RunDir 'report.html'), $false, $enc)
    $m = New-Object IO.StreamWriter((Join-Path $RunDir 'report.md'), $false, $enc)
    try {
        $h.NewLine = "`n"; $m.NewLine = "`n"
        $h.WriteLine('<!DOCTYPE html>'); $h.WriteLine('<html lang="en"><head><meta charset="utf-8"><title>SQL Server diagnostic report ' + (ConvertTo-ReportHtml $when) + '</title>' + (Get-ReportFaviconTag))
        $h.WriteLine('<style>' + $style + '</style></head><body>')
        $h.WriteLine('<h1>SQL Server diagnostic report</h1>')
        $h.WriteLine('<p class="meta">' + (ConvertTo-ReportHtml ($meta + ' ' + $state)) + '</p>')
        $m.WriteLine('# SQL Server diagnostic report'); $m.WriteLine(''); $m.WriteLine((ConvertTo-ReportMd ($meta + ' ' + $state))); $m.WriteLine('')
        if ($Script:Report.Anonymise) { $h.WriteLine('<p class="note">' + (ConvertTo-ReportHtml $anonNote) + '</p>'); $m.WriteLine('> ' + (ConvertTo-ReportMd $anonNote)); $m.WriteLine('') }
        # Summary: one row per instance.
        $h.WriteLine('<h2>Summary</h2><table><thead><tr><th>Instance</th><th>Connected</th><th>Version</th><th>Scripts ok</th><th>Scripts failed</th></tr></thead><tbody>')
        $m.WriteLine('## Summary'); $m.WriteLine(''); $m.WriteLine('| Instance | Connected | Version | Scripts ok | Scripts failed |'); $m.WriteLine('| --- | --- | --- | --- | --- |')
        foreach ($s in $Result.Servers) {
            $cells = @((Get-ReportInstanceName $s.Server), $(if ($s.Connected) { 'yes' } else { 'no' }), [string]$s.Version, ((@($s.Ok) | ForEach-Object { ConvertFrom-RunnerToken $_ }) -join ', '), ((@($s.Failed) | ForEach-Object { ConvertFrom-RunnerToken $_ }) -join ', '))
            $h.WriteLine('<tr>' + (($cells | ForEach-Object { '<td>' + (ConvertTo-ReportHtml $_) + '</td>' }) -join '') + '</tr>')
            $m.WriteLine('| ' + (($cells | ForEach-Object { ConvertTo-ReportMd $_ }) -join ' | ') + ' |')
        }
        $h.WriteLine('</tbody></table>'); $m.WriteLine('')
        foreach ($s in $Result.Servers) {
            $name = Get-ReportInstanceName $s.Server
            $n = $Script:Report.Index[$s.Server]
            $h.WriteLine('<h2>' + (ConvertTo-ReportHtml $name) + '</h2>')
            $m.WriteLine('## ' + (ConvertTo-ReportMd $name)); $m.WriteLine('')
            $errs = @($Result.Errors | Where-Object { $_.Server -eq $s.Server })
            $lines = New-Object System.Collections.Generic.List[string]
            if (-not $s.Connected) { $lines.Add('Could not connect. See run.log.') }
            foreach ($e in $errs) {
                if ($Script:Report.Anonymise) { $lines.Add((ConvertFrom-RunnerToken $e.Script) + ' failed. See run.log.') }
                else { $lines.Add((ConvertFrom-RunnerToken $e.Script) + ' failed: ' + $e.Error) }
            }
            foreach ($l in $lines) { $h.WriteLine('<p class="note">' + (ConvertTo-ReportHtml $l) + '</p>'); $m.WriteLine('> ' + (ConvertTo-ReportMd $l)); $m.WriteLine('') }
            foreach ($ext in 'html', 'md') {
                $part = Join-Path $Script:Report.Dir ('s' + $n + '.' + $ext)
                if (Test-Path -LiteralPath $part) {
                    $w = $(if ($ext -eq 'html') { $h } else { $m })
                    $w.Flush()
                    $rd = New-Object IO.StreamReader($part, $enc)
                    try { while ($null -ne ($line = $rd.ReadLine())) { $w.WriteLine($line) } } finally { $rd.Dispose() }
                }
            }
        }
        $upNote = 'Nothing was uploaded.'
        if ($Opt.Upload) { $upNote = 'Upload was ticked: run.log and manifest.json list each file sent to SQLDBA.ORG (this report and the zip were not sent).' }
        $h.WriteLine('<p class="meta">Made by the sp_triage runner on this computer. ' + (ConvertTo-ReportHtml $upNote) + '</p></body></html>')
        $m.WriteLine('Made by the sp_triage runner on this computer. ' + $upNote)
    } finally { $h.Dispose(); $m.Dispose() }
    Remove-Item -LiteralPath $Script:Report.Dir -Recurse -Force -ErrorAction SilentlyContinue
}

function Invoke-RunnerRun($Servers, $Opt) {
    # One run over every server. Returns the exit code.
    if ($Opt.ReadOnly) { $Items = @(@($Bundle | Where-Object { -not $_.Install -and @($_.Writes).Count -eq 0 -and $_.Default } | Sort-Object { $_.Order }) + @(Get-RunnerCorpusItem)) }
    else { $Items = @(Get-RunnerSelection $Opt.Scripts) }    # one script is one hashtable: keep it an array
    if (-not $Opt.ReadOnly) { Set-RunnerTarget $Items $Opt }
    $root = $Opt.OutputRoot
    if ([string]::IsNullOrEmpty($root)) { $root = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'SQLDBA-Runner' }
    $stamp = (Get-Date).ToString('yyyyMMdd_HHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $runDir = Join-Path $root $stamp
    $i = 1
    while (Test-Path -LiteralPath $runDir) { $i++; $runDir = Join-Path $root ($stamp + '_' + $i) }
    [void](New-Item -ItemType Directory -Path $runDir -Force)
    $Script:Status.RunDir = $runDir
    $Script:Status.Total = [Math]::Max(1, $Servers.Count * $Items.Count)
    $Script:Status.Done = 0
    $Script:Log = New-Object IO.StreamWriter((Join-Path $runDir 'run.log'), $false, (New-Object Text.UTF8Encoding($true)))
    $Script:Report = $null
    $Script:Docs = $null
    if (-not $Opt.PlanOnly) {
        $Script:Report = @{ Dir = (Join-Path $runDir '.report-parts'); Index = @{}; Anonymise = [bool]$Opt.Anonymise }
        [void](New-Item -ItemType Directory -Path $Script:Report.Dir -Force)
        $Script:Docs = @{ Dir = (Join-Path $runDir 'documentation'); Pending = @{}; Done = (New-Object System.Collections.Generic.List[object]); AsBuiltName = @{}; Anonymise = [bool]$Opt.Anonymise; Result = $null }
    }
    Initialize-RunnerAnon (@($Servers) + @($Script:LocalSkipped | ForEach-Object { $_.Server })) ([bool]$Opt.Anonymise)   # skipped instances are named in run.log too
    $result = @{ Servers = (New-Object System.Collections.Generic.List[object]); Files = (New-Object System.Collections.Generic.List[object]); Errors = (New-Object System.Collections.Generic.List[object]); Cancelled = $false }
    if ($null -ne $Script:Docs) { $Script:Docs.Result = $result }
    $exit = 0
    $upTarget = $null
    $upAz = $null
    $upPrep = ''
    $upload = [ordered]@{ ticked = [bool]$Opt.Upload }
    $runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        $self = ''
        if ($PSCommandPath) { $self = Get-RunnerFileSha256 $PSCommandPath }
        Write-RunLog ('sp_triage runner ' + $RunnerVersion + ' (scripts from ' + $BundleSource + ')')
        Write-RunLog ('Runner file: ' + $PSCommandPath + ' SHA-256 ' + $self)
        # With "Anonymise names" this computer and user are not logged: this line is written before the server reports its
        # name, so a runner run ON the server would leave its machine name in run.log (client run 2026-12-18).
        $who = $(if ($null -ne $Script:Anon) { 'Computer and user: not logged (Anonymise names is on)' } else { 'Computer: ' + $env:COMPUTERNAME + ', user: ' + $env:USERDOMAIN + '\' + $env:USERNAME })
        Write-RunLog ($who + ', PowerShell ' + $PSVersionTable.PSVersion + ', ' + $ExecutionContext.SessionState.LanguageMode)
        $auth = 'Windows authentication'
        if ($null -ne $Opt.Credential) { $auth = 'SQL login ' + $Opt.Credential.UserName + ' (password not logged)' }
        elseif ($Opt.Entra -eq 'Mfa') { $auth = 'Entra ID (MFA, sign in with a code; tenant ' + $(if ($Opt.EntraTenant) { $Opt.EntraTenant } else { 'organizations' }) + '; token in memory only, not logged)' }
        Write-RunLog ('Connection: ' + $auth + ', Encrypt=' + $Opt.Encrypt + ', TrustServerCertificate=' + $Opt.TrustServerCertificate + ', database master, query timeout ' + $Opt.QueryTimeout + ' s')
        if ($Opt.ReadOnly) {
            Write-RunLog ('Mode: READ-ONLY. Nothing is installed or changed: ' + $CorpusCount + ' corpus checks (' + $CorpusSource + '), one plain query each, at most ' + $Opt.CheckTimeout + ' s each, and the as-built facts query.')
            if ($null -ne $Opt.Scripts -and @($Opt.Scripts).Count -gt 0) { Write-RunLog 'Read-only mode runs the corpus checks and the as-built facts only; the script choice is not used.' 'WARN' }
        } else {
            Write-RunLog ('Options: Update existing procedures=' + [bool]$Opt.UpdateExisting + ', Update procedures that differ=' + [bool]$Opt.UpdateOutdated + ', Remove procedures after the run=' + [bool]$Opt.RemoveAfter + ', Anonymise names=' + [bool]$Opt.Anonymise + ', Use latest results on the server=' + [bool]$Opt.UseLatest + ', Plan only=' + [bool]$Opt.PlanOnly)
            Write-RunLog ('Target: database ' + $Script:Target.Db + ', schema ' + $Script:Target.Schema + $(if ($Opt.Pack) { '; PACK: every procedure and results table gets the run tag ' + $Opt.Tag + ', runs side by side with anything already there, and is removed after the run' } else { '' }) + '.')
        }
        Write-RunLog ('Scripts: ' + (($Items | ForEach-Object { $_.Id }) -join ', '))
        if ($null -ne $Script:LocalFound) {
            Write-RunLog ('Local instances on this computer (' + @($Script:LocalFound).Count + '): ' + ((@($Script:LocalFound) | ForEach-Object { $_.Server + ' [' + $_.State + ']' }) -join ', ') + '. Connect timeout ' + $Opt.ConnectTimeout + ' s.')
            foreach ($k in $Script:LocalSkipped) { Write-RunLog ('[' + $k.Server + '] Skipped: service ' + $k.Service + ' is ' + $k.State + ', not running. Not a failure.') 'WARN' }
        }
        Write-RunLog ('Servers (' + $Servers.Count + '): ' + ($Servers -join ', '))
        Write-RunLog ('Output folder: ' + $runDir)
        if ($Opt.Upload -and $Opt.PlanOnly) {
            Write-RunLog 'Upload is ticked; this check uploads nothing (the upload file was read and looks right).'
            $azFolder = Get-RunnerAzCopyFolder
            try {
                $az = Get-RunnerAzCopy $azFolder $false
                if ($az.Path) { Write-RunLog ('Upload: azcopy.exe found in ' + $azFolder + ', signed by Microsoft Corporation.') }
                else { Write-RunLog ('Upload: azcopy.exe is not in ' + $azFolder + '; Run downloads it from Microsoft (' + $Script:AzCopyDownloadUrl + ') and checks its signature first.') }
            } catch { Write-RunLog ('Upload: ' + $_.Exception.Message) 'ERROR'; $result.Errors.Add(@{ Server = ''; Script = '(upload)'; Error = $_.Exception.Message }) }
        }
        elseif ($Opt.Upload) {
            $upTarget = Read-RunnerUploadTarget $Opt.UploadTokenFile
            $azFolder = Get-RunnerAzCopyFolder
            try { $upAz = Get-RunnerAzCopy $azFolder $true }
            catch { $upPrep = $_.Exception.Message; throw ('Upload: ' + $upPrep + ' Nothing was run.') }
            if ($upAz.Downloaded) { Write-RunLog ('Upload: azcopy.exe was not in ' + $azFolder + ': downloaded from Microsoft (' + $Script:AzCopyDownloadUrl + '); signature Valid, Microsoft Corporation.') 'OK' }
            else { Write-RunLog ('Upload: using azcopy.exe in ' + $azFolder + ' (signature Valid, Microsoft Corporation).') }
            $what = 'the sp_triage, sp_Blitz and quickview CSVs'
            if ($Opt.Anonymise) { $what = 'only the anonymised sp_triage results (named Instance 1, 2, ...; copies in the upload folder)' }
            Write-RunLog ('Upload: ON. After the run, ' + $what + ' are sent to ' + $upTarget.Shown + ' with azcopy, one file at a time, with the token from ' + $Opt.UploadTokenFile + ' (the token is not logged). Run id ' + $runId + '.')
        }
        else { Write-RunLog 'Nothing is uploaded. Results stay in the output folder on this computer.' }
        $si = 0
        foreach ($s in $Servers) {
            $si++
            if ($result.Cancelled -or (Test-RunnerCancel)) { Write-RunLog ("[$s] Skipped: the run was cancelled.") 'WARN'; continue }
            # One state file per server: a server whose settings could not be put back keeps its own record.
            $Script:CleanupStateName = 'cleanup-state-' + $si.ToString('000') + '.json'
            Invoke-ServerRun $s $Items $Opt $runDir $result
            try { Write-ServerDocs $s $result $Opt }
            catch {
                Write-RunLog ("[$s] Could not write the documentation: " + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere "[$s] Documentation: " $_
                $result.Errors.Add(@{ Server = $s; Script = '(documentation)'; Error = $_.Exception.Message })
            }
        }
        $reached = @($result.Servers | Where-Object { $_.Connected }).Count
        $noConnect = @($result.Servers | Where-Object { -not $_.Connected }).Count
        Write-RunLog ('Instances: ' + $reached + ' reached, ' + $Script:LocalSkipped.Count + ' skipped (not running), ' + $noConnect + ' could not connect.') $(if ($noConnect -gt 0) { 'WARN' } else { 'INFO' })
        if ($result.Errors.Count -gt 0) { $exit = 1 }
        if ($reached -eq 0) { $exit = 4 }
        if ($result.Cancelled) { $exit = 5 }
        if ($Script:SettingsNotPutBack.Count -gt 0) {
            $exit = 6
            Write-RunLog ('Server settings that could NOT be put back: ' + ($Script:SettingsNotPutBack -join '; ') + '. Check them by hand.') 'ERROR'
        }
    } catch {
        Write-RunLog ('Run stopped: ' + $_.Exception.Message) 'ERROR'
        $exit = 1
    } finally {
        if ($upPrep -ne '') {
            $upload = [ordered]@{ ticked = $true; destination = $upTarget.Shown; runId = $runId; ok = $false; sent = 0; failed = 0; skipped = 'nothing was run or sent'; error = (Hide-RunnerSas $upPrep $upTarget); files = @() }
            $exit = Get-RunnerUploadExit $exit $upload
        }
        elseif ($null -ne $upTarget -and $null -ne $upAz) {
            if ($result.Cancelled -or $exit -eq 4 -or $exit -eq 5) {
                $upload = [ordered]@{ ticked = $true; destination = $upTarget.Shown; runId = $runId; ok = $true; sent = 0; failed = 0; skipped = 'the run was cancelled or reached no server: nothing was sent'; files = @() }
                Write-RunLog ('Upload: ' + $upload.skipped + '.') 'WARN'
            } else {
                try { $upload = Invoke-RunnerUpload $upTarget $runDir $result $runId $upAz }
                catch {
                    $upload = [ordered]@{ ticked = $true; destination = $upTarget.Shown; runId = $runId; ok = $false; sent = 0; failed = 0; skipped = ''; error = (Hide-RunnerSas $_.Exception.Message $upTarget); files = @() }
                    Write-RunLog ('Upload FAILED: ' + $upload.error) 'ERROR'
                }
                $exit = Get-RunnerUploadExit $exit $upload
            }
        } elseif ($Opt.Upload -and -not $Opt.PlanOnly) {
            # The run stopped before the upload was prepared (that error is above).
            $upload = [ordered]@{ ticked = $true; ok = $false; sent = 0; failed = 0; skipped = 'the run stopped before the upload started'; files = @() }
        }
        $reports = @()
        if (-not $Opt.PlanOnly) {
            try {
                Write-RunReport $runDir $result $Opt $Items $stamp $exit
                Protect-RunnerRunDir $runDir
                $reports = @('report.html', 'report.md' | ForEach-Object { [ordered]@{ file = $_; sha256 = (Get-RunnerFileSha256 (Join-Path $runDir $_)) } })
                Write-RunLog 'Report: report.html and report.md (one section per instance and per result set).'
            } catch { Write-RunLog ('Could not write the report: ' + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere '' $_ }
            try {
                Write-DocIndex $runDir
                Protect-RunnerRunDir $runDir
                if ($null -ne $Script:Docs -and (Test-Path -LiteralPath $Script:Docs.Dir)) {
                    foreach ($df in (Get-ChildItem -LiteralPath $Script:Docs.Dir -File | Sort-Object Name)) { $reports += [ordered]@{ file = ('documentation\' + $df.Name); sha256 = (Get-RunnerFileSha256 $df.FullName) } }
                    Write-RunLog ('Documentation: documentation\index.html, and a health summary and an as-built per instance (.html and .md).')
                }
            } catch { Write-RunLog ('Could not write the documentation index: ' + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere '' $_ }
        }
        $manifest = [ordered]@{
            runner = [ordered]@{ version = $RunnerVersion; file = [string]$PSCommandPath; sha256 = $self; scriptsFrom = $BundleSource }
            started = $stamp
            computer = $(if ($null -ne $Script:Anon) { '(hidden: Anonymise names)' } else { $env:COMPUTERNAME })
            skippedNotRunning = @($Script:LocalSkipped | ForEach-Object { [ordered]@{ server = (Protect-RunnerText $_.Server); service = $_.Service; state = $_.State } })
            options = [ordered]@{ readOnly = [bool]$Opt.ReadOnly; pack = [bool]$Opt.Pack; tag = [string]$Opt.Tag; targetDatabase = [string]$Script:Target.Db; targetSchema = [string]$Script:Target.Schema; updateOutdated = [bool]$Opt.UpdateOutdated; useLatest = [bool]$Opt.UseLatest; upload = [bool]$Opt.Upload; updateExisting = [bool]$Opt.UpdateExisting; removeAfter = [bool]$Opt.RemoveAfter; anonymise = [bool]$Opt.Anonymise; planOnly = [bool]$Opt.PlanOnly; encrypt = [bool]$Opt.Encrypt; trustServerCertificate = [bool]$Opt.TrustServerCertificate; windowsAuth = ($null -eq $Opt.Credential -and $Opt.Entra -ne 'Mfa'); entraMfa = ($Opt.Entra -eq 'Mfa') }
            scripts = @($Items | ForEach-Object { [ordered]@{ id = $_.Id; file = $_.SqlFileName; sha256 = $_.Sha256; source = $_.Source } })
            servers = @($result.Servers | ForEach-Object { [ordered]@{ server = $_.Server; connected = $_.Connected; version = $_.Version; sysadmin = $_.Sysadmin; engineEdition = $_.EngineEdition; ok = @($_.Ok); failed = @($_.Failed); notApplicable = @($_.NotApplicable); created = @($_.Created); removed = @($_.Removed); settingsPutBack = @($_.SettingsPutBack); plan = @($_.Plan | ForEach-Object { [ordered]@{ script = $_.Script; kind = $_.Kind; object = $_.Object; action = $_.Action; text = $_.Text; advice = [string]$_.Advice } }) } })
            reports = $reports
            files = @($result.Files | ForEach-Object { [ordered]@{ file = $_.File; server = $_.Server; script = $_.Script; rows = $_.Rows; columns = $_.Columns; sha256 = $_.Sha256 } })
            errors = @($result.Errors | ForEach-Object { [ordered]@{ server = $_.Server; script = $_.Script; error = $_.Error } })
            cancelled = $result.Cancelled
            settingsNotPutBack = @($Script:SettingsNotPutBack | ForEach-Object { $_ })
            upload = $upload
            exitCode = $exit
        }
        $json = $manifest | ConvertTo-Json -Depth 8
        $json = Protect-RunnerText $json
        [IO.File]::WriteAllText((Join-Path $runDir 'manifest.json'), $json, (New-Object Text.UTF8Encoding($false)))
        try { $keyPath = Save-RunnerAnonKey $runDir; if ($keyPath -ne '') { Write-RunLog ('Anonymise names: the files name each server Instance 1, 2, ... The key (label -> real name) is ' + (Split-Path -Leaf $keyPath) + ', BESIDE the run folder: it is not in the folder or its zip. Keep it; do not send it.') 'OK' } }
        catch { Write-RunLog ('Anonymise names: could not write the names key: ' + $_.Exception.Message) 'ERROR' }
        if ($Opt.PlanOnly) { Write-RunLog ('Check finished. Exit code ' + $exit + '. Nothing was installed or run; ' + $result.Errors.Count + ' errors.') $(if ($exit -eq 0) { 'OK' } else { 'WARN' }) }
        else { Write-RunLog ('Finished. Exit code ' + $exit + '. ' + $result.Files.Count + ' CSV files, ' + $result.Errors.Count + ' errors.') $(if ($exit -eq 0) { 'OK' } else { 'WARN' }) }
        $Script:Log.Dispose(); $Script:Log = $null
        $zip = $runDir + '.zip'
        if ($Opt.PlanOnly) { $zip = '' }
        if ($zip -ne '') { try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
            [IO.Compression.ZipFile]::CreateFromDirectory($runDir, $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
            Write-RunLog ('Zip: ' + $zip) 'OK'
        } catch { Write-RunLog ('Could not make the zip: ' + $_.Exception.Message) 'ERROR' } }
        $Script:Status.Finished = $true
        $Script:Status.ExitCode = $exit
        Set-RunnerProgress 'Finished'
        if ([string]::IsNullOrEmpty($JobDir)) { Write-Progress -Activity 'sp_triage runner' -Completed }
    }
    return $exit
}

function Invoke-RunnerCleanup([string] $StatePath, $Opt) {
    # -CleanupStateFile: one state file, or the job folder (every cleanup-state*.json in it, one per server).
    # Returns 0 when every server's settings are back, else 6.
    if (Test-Path -LiteralPath $StatePath -PathType Container) { $files = @(Get-ChildItem -LiteralPath $StatePath -Filter 'cleanup-state*.json' | Sort-Object Name | ForEach-Object { $_.FullName }) }
    else { $files = @($StatePath) }
    $code = 0
    foreach ($f in $files) { if ((Invoke-RunnerCleanupOne $f $Opt) -ne 0) { $code = 6 } }
    if ($files.Count -eq 0) { Write-RunLog 'No clean-up record was found: nothing to put back.' }
    $Script:Status.Finished = $true; $Script:Status.ExitCode = $code; Save-RunnerStatus
    return $code
}

function Invoke-RunnerCleanupOne([string] $StatePath, $Opt) {
    # After the window's "Stop now" (or a run whose settings could not be put back): put settings back and, when
    # asked, remove what the run created. Returns 0 when the settings are back (and, with Remove after, what the run
    # created is gone), else 6. The lines go to the run's own run.log too, and on failure the state is copied into its
    # folder.
    $st = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
    $runDir = [string]$st.RunDir
    # A run that was killed has no manifest.json; a run that finished and only failed to put a setting back has one.
    $stopped = $true
    if ($runDir -ne '' -and (Test-Path -LiteralPath $runDir)) {
        $stopped = -not (Test-Path -LiteralPath (Join-Path $runDir 'manifest.json'))
        $Script:Log = New-Object IO.StreamWriter((Join-Path $runDir 'run.log'), $true, (New-Object Text.UTF8Encoding($false)))
        $Script:Status.RunDir = $runDir
    }
    $failedBefore = $Script:SettingsNotPutBack.Count
    $code = 6
    try {
        $before = @{}
        foreach ($p in $st.Config.PSObject.Properties) { $before[$p.Name] = @{ Value = [long]$p.Value.Value; InUse = [long]$p.Value.InUse; Advanced = [bool]$p.Value.Advanced } }
        if ($stopped) { Write-RunLog ('[' + $st.Server + '] Clean-up after the run was stopped.') 'WARN' }
        else { Write-RunLog ('[' + $st.Server + '] Trying again to put back the server settings the run could not put back.') 'WARN' }
        $conn = New-RunnerConnection $st.Server $Opt
        try {
            [void](Restore-RunnerConfig $conn $before $st.Server)
            if ($st.RemoveAfter) {
                $cands = @($st.Planned | ForEach-Object { @{ Db = $_.Db; Schema = $_.Schema; Name = $_.Name; Kind = $_.Kind } })
                if ($cands.Count -eq 0) { $cands = @($st.Created | ForEach-Object { @{ Db = $_.Db; Schema = $_.Schema; Name = $_.Name; Kind = $_.Kind } }) }
                $objs = @($cands | Where-Object { $null -ne (Get-RunnerObjectState $conn $_) })
                if ($objs.Count -gt 0) { [void](Remove-RunnerObjects $conn $objs $st.Server) }
                else { Write-RunLog ('[' + $st.Server + '] Nothing this run created is left to remove.') }
            }
        } finally { $conn.Dispose() }
        if ($Script:SettingsNotPutBack.Count -eq $failedBefore) { $code = 0 }
    } catch {
        Write-RunLog ('[' + $st.Server + '] The clean-up FAILED: ' + $_.Exception.Message + '. Server settings may NOT be put back. Check them by hand.') 'ERROR'
        Write-RunnerErrorWhere ('[' + $st.Server + '] ') $_
    }
    if ($code -eq 0) {
        Write-RunLog ('[' + $st.Server + '] Clean-up done: server settings match the record taken before the run.') 'OK'
        Remove-Item -LiteralPath $StatePath -ErrorAction SilentlyContinue
    } elseif ($runDir -ne '' -and (Test-Path -LiteralPath $runDir)) {
        $keep = Join-Path $runDir (Split-Path -Leaf $StatePath)
        Copy-Item -LiteralPath $StatePath -Destination $keep -Force
        Write-RunLog ('The settings recorded before the run are kept in ' + $keep + '.') 'ERROR'
    }
    if ($stopped) { Write-RunLog 'The run was stopped: manifest.json and the zip were not written for it.' 'WARN' }
    if ($null -ne $Script:Log) { $Script:Log.Dispose(); $Script:Log = $null }
    return $code
}

function Read-RunnerStdinAscii([IO.Stream] $Stream) {
    # One line of bytes, up to LF, read as ASCII. Bytes over 127 (a byte-order mark the window's console added) become
    # '?', which ConvertFrom-RunnerStdinPassword drops with anything else before the base64 text.
    $ms = New-Object IO.MemoryStream
    while (($b = $Stream.ReadByte()) -ge 0) { if ($b -eq 10) { break }; $ms.WriteByte([byte]$b) }
    return [Text.Encoding]::ASCII.GetString($ms.ToArray())
}

function ConvertFrom-RunnerStdinPassword([string] $Line, [bool] $Base64) {
    # The window sends base64(UTF-8) with -PasswordStdinBase64, so a character outside the console code page arrives
    # intact. A console in UTF-8 can put a byte-order mark in front, which this hidden console reads as other
    # characters: anything before the first base64 character is dropped. A plain -PasswordFromStdin password is used
    # as typed, less a leading byte-order mark.
    if ($null -eq $Line) { return '' }
    if ($Base64) {
        $t = ($Line -replace '^[^A-Za-z0-9+/=]+', '').Trim()
        return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($t))
    }
    return $Line.TrimStart([char]0xFEFF)
}

function Get-RunnerOptions {
    $cred = $SqlCredential
    if ($null -eq $cred -and $SqlLogin -ne '') {
        if ($PasswordFromStdin -or $PasswordStdinBase64) {
            if ($PasswordStdinBase64) { $line = Read-RunnerStdinAscii ([Console]::OpenStandardInput()) } else { $line = [Console]::In.ReadLine() }
            $plain = ConvertFrom-RunnerStdinPassword $line ([bool]$PasswordStdinBase64)
            $sec = New-Object System.Security.SecureString
            foreach ($c in $plain.ToCharArray()) { $sec.AppendChar($c) }
            $plain = $null
        } else {
            $sec = Read-Host -AsSecureString ('Password for SQL login ' + $SqlLogin)
        }
        $cred = New-Object System.Management.Automation.PSCredential($SqlLogin, $sec)
    }
    $tag = ''
    if ($Pack) { $tag = '_sqldba_' + [guid]::NewGuid().ToString('N').Substring(0, 8) }
    return @{
        Credential = $cred; UpdateExisting = [bool]$UpdateExisting; RemoveAfter = ([bool]$RemoveAfter -or [bool]$Pack); Anonymise = [bool]$Anonymise; PlanOnly = [bool]$PlanOnly
        UpdateOutdated = [bool]$UpdateOutdated; Pack = [bool]$Pack; Tag = $tag; TargetDatabase = $TargetDatabase; TargetSchema = $TargetSchema
        ReadOnly = [bool]$ReadOnly; CheckTimeout = [Math]::Max(5, $CheckTimeout); UseLatest = [bool]$UseLatest
        Upload = [bool]$Upload; UploadTokenFile = $UploadTokenFile
        Encrypt = (-not $NoEncrypt); TrustServerCertificate = (-not $NoTrustServerCertificate); QueryTimeout = $QueryTimeout
        ConnectTimeout = $ConnectTimeout; Scripts = $Scripts; OutputRoot = $OutputRoot
        Entra = $(if ($EntraMfa -and $null -eq $cred) { 'Mfa' } else { '' }); EntraTenant = $EntraTenant; EntraClientId = $EntraClientId
    }
}

function Test-RunnerOptions($Opt) {
    # '' when the options fit together, else the plain reason (a usage error: exit code 2, nothing connected).
    if (-not [string]::IsNullOrEmpty($Opt.UploadTokenFile) -and -not $Opt.Upload) { return '-UploadTokenFile is used only with -Upload; without -Upload nothing is uploaded. Add -Upload, or leave the file out.' }
    if ($Opt.Upload) {
        if ($Opt.ReadOnly) { return '-Upload sends the sp_triage, sp_Blitz and quickview results, which -ReadOnly does not make: nothing would be sent.' }
        try { [void](Read-RunnerUploadTarget $Opt.UploadTokenFile) } catch { return ('Upload: ' + $_.Exception.Message) }
    }
    if ($Opt.ReadOnly -and $CorpusCount -lt 1) {
        return 'This runner carries no read-only checks (-ReadOnly). SQLTriage check packs are licensed to each client by SQLDBA.ORG.'
    }
    if ($Opt.ReadOnly) {
        $bad = @()
        if ($Opt.Pack) { $bad += '-Pack' }; if ($Opt.UpdateExisting) { $bad += '-UpdateExisting' }; if ($Opt.UpdateOutdated) { $bad += '-UpdateOutdated' }
        if ($RemoveAfter) { $bad += '-RemoveAfter' }; if ($Opt.Anonymise) { $bad += '-Anonymise' }; if ($Opt.UseLatest) { $bad += '-UseLatest' }
        if ($Opt.TargetDatabase -ne 'master' -or $Opt.TargetSchema -ne 'dbo') { $bad += '-TargetDatabase/-TargetSchema' }
        if ($bad.Count -gt 0) { return ('-ReadOnly installs nothing, so ' + ($bad -join ', ') + ' cannot be used with it.') }
        return ''
    }
    $why = Test-RunnerTargetName $Opt.TargetDatabase $Opt.TargetSchema
    if ($why -ne '') { return $why }
    if ($Opt.Pack -and $Opt.UseLatest) { return '-Pack runs fresh copies under new names, so there are no earlier results to use: -UseLatest cannot be used with it.' }
    $moved = ($Opt.TargetDatabase -ne 'master' -or $Opt.TargetSchema -ne 'dbo' -or $Opt.Pack)
    if ($moved) {
        $fixed = @(Get-RunnerSelection $Opt.Scripts | Where-Object { @(@($_.Objects) + @($_.Writes) | Where-Object { -not ($_.Db -eq 'master' -and $_.Schema -eq 'dbo' -and ($_.Kind -eq 'Procedure' -or $_.Kind -eq 'Table')) }).Count -gt 0 })
        if ($fixed.Count -gt 0) { return (($fixed | ForEach-Object { $_.Id }) -join ', ') + ' always installs in its own fixed places (' + ((@($fixed | ForEach-Object { @($_.Objects) + @($_.Writes) }) | ForEach-Object { Get-ObjectDisplayName $_ }) -join ', ') + '), so it cannot follow -TargetDatabase, -TargetSchema or -Pack. Leave it out (it is off by default), or use the default target.' }
    }
    return ''
}

# ---------------------------------------------------------------------------------------------------------------
# Commands that stop early: -SelfTest, -ListScripts, -ExtractScripts
# ---------------------------------------------------------------------------------------------------------------
if ($SelfTest) {
    $bad = 0
    foreach ($b in $Bundle) {
        try {
            $t = Get-RunnerScriptText $b
            $n = (Split-SqlBatches $t).Count
            Write-Host ('OK    ' + $b.Id + '  ' + $b.SqlFileName + '  sha256 ' + $b.Sha256 + '  ' + $n + ' batches')
        } catch { $bad++; Write-Host ('FAIL  ' + $b.Id + '  ' + $_.Exception.Message) -ForegroundColor Red }
    }
    Write-Host ('sp_triage runner ' + $RunnerVersion + ': ' + $Bundle.Count + ' scripts, ' + $bad + ' failed.')
    if ($bad -gt 0) { exit 1 } else { exit 0 }
}

if ($ListScripts) {
    foreach ($b in ($Bundle | Sort-Object { $_.Order })) {
        $d = ''; if (-not $b.Default) { $d = ' (not run by default)' }
        Write-Host ($b.Id + $d + ': ' + $b.Title)
        Write-Host ('    file ' + $b.SqlFileName + ', sha256 ' + $b.Sha256)
        Write-Host ('    ' + (ConvertFrom-RunnerToken $b.ObjectText))
        if ($b.Note) { Write-Host ('    ' + $b.Note) }
    }
    exit 0
}

if ($ExtractScripts -ne '') {
    if (-not (Test-Path -LiteralPath $ExtractScripts)) { [void](New-Item -ItemType Directory -Path $ExtractScripts -Force) }
    foreach ($b in $Bundle) {
        $p = Join-Path $ExtractScripts $b.SqlFileName
        [IO.File]::WriteAllText($p, (Get-RunnerScriptText $b), (New-Object Text.UTF8Encoding($true)))
        Write-Host ('Wrote ' + $p)
    }
    exit 0
}

function Get-RunnerPowerShellPath {
    # The worker and the STA relaunch run in Windows PowerShell 5.1 (System.Data.SqlClient, WinForms), even when
    # this file was started from PowerShell 7.
    $p = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    return (Join-Path $PSHOME 'powershell.exe')
}

function Get-RunnerPolicyArguments {
    # Started from PowerShell 7, the child is Windows PowerShell 5.1, whose own execution policy (Restricted by
    # default on client Windows) would refuse this file although PowerShell 7 already allowed it. A policy set by
    # Group Policy still wins over this argument.
    if ($PSVersionTable.PSEdition -ne 'Desktop') { return @('-ExecutionPolicy', 'Bypass') }
    return @()
}

function ConvertTo-ArgumentString([string[]] $Arguments) {
    # One Windows command line (CommandLineToArgvW quoting): survives spaces, quotes and a trailing backslash.
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($a in @($Arguments)) {
        if ($null -eq $a) { $a = '' }
        if ($a -ne '' -and $a -notmatch '[\s"]') { $parts.Add($a); continue }
        $sb = New-Object Text.StringBuilder
        [void]$sb.Append('"')
        $bs = 0
        foreach ($c in $a.ToCharArray()) {
            if ($c -eq '\') { $bs++; continue }
            if ($c -eq '"') { [void]$sb.Append('\' * (2 * $bs + 1)).Append('"'); $bs = 0; continue }
            [void]$sb.Append('\' * $bs).Append($c); $bs = 0
        }
        [void]$sb.Append('\' * (2 * $bs)).Append('"')
        $parts.Add($sb.ToString())
    }
    return ($parts -join ' ')
}

# ---------------------------------------------------------------------------------------------------------------
# Worker and headless runs
# ---------------------------------------------------------------------------------------------------------------
if ($JobDir -ne '' -or $NoGui -or $CleanupStateFile -ne '') {
    $servers = Get-ServerListFromText (@($ServerList) + @($(if ($ServerListFile -ne '') { Get-Content -LiteralPath $ServerListFile -Encoding UTF8 })))
    if ($AllLocalInstances -and $CleanupStateFile -eq '') {
        # Discovery: a short login timeout so an instance we cannot log in to fails fast; -ConnectTimeout still wins.
        if (-not $Script:ConnectTimeoutGiven) { $ConnectTimeout = 5 }
        $Script:LocalFound = Get-RunnerLocalInstances
        [void](Add-RunnerLocalServers $servers $Script:LocalFound $Script:LocalSkipped)
    }
    if ($JobDir -ne '') {
        $Script:JobLog = New-Object IO.StreamWriter((Join-Path $JobDir 'job.log'), $true, (New-Object Text.UTF8Encoding($false)))
    }
    $code = 2
    try {
        $opt = Get-RunnerOptions
        $usage = ''
        if ($CleanupStateFile -eq '') { $usage = Test-RunnerOptions $opt }
        if ($usage -ne '') { Write-RunLog $usage 'ERROR'; $code = 2; $Script:Status.Finished = $true; $Script:Status.ExitCode = $code; Save-RunnerStatus }
        elseif ($CleanupStateFile -ne '') { $code = Invoke-RunnerCleanup $CleanupStateFile $opt }
        elseif ($servers.Count -eq 0 -and $AllLocalInstances) {
            if (@($Script:LocalFound).Count -eq 0) { Write-RunLog ('No SQL Server instance is installed on ' + $env:COMPUTERNAME + ' (nothing under HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL). Nothing to run.') 'WARN' }
            else { Write-RunLog ('No SQL Server instance is running on ' + $env:COMPUTERNAME + ': ' + ((@($Script:LocalFound) | ForEach-Object { $_.Server + ' [' + $_.State + ']' }) -join ', ') + '. Nothing to run.') 'WARN' }
            $code = 0
        }
        elseif ($servers.Count -eq 0) { Write-RunLog 'No server names given. Use -ServerList, -ServerListFile or -AllLocalInstances.' 'ERROR'; $code = 2 }
        else { $code = Invoke-RunnerRun $servers $opt }
    } catch {
        Write-RunLog ('Stopped: ' + $_.Exception.Message) 'ERROR'
        $code = 1
        $Script:Status.Finished = $true; $Script:Status.ExitCode = $code; Save-RunnerStatus
    } finally {
        if ($null -ne $Script:JobLog) { $Script:JobLog.Dispose() }
    }
    exit $code
}

# ---------------------------------------------------------------------------------------------------------------
# The window. It never runs SQL itself: Check servers and Run start this same file as a hidden worker process
# (-JobDir), and a timer shows the worker's log and progress. So the window never freezes, and a computer that only
# allows signed scripts runs the same signed file for the work.
# ---------------------------------------------------------------------------------------------------------------
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA' -and $PSCommandPath) {
    $argList = @('-NoProfile', '-STA') + @(Get-RunnerPolicyArguments) + @('-File', $PSCommandPath) + @($MyInvocation.UnboundArguments)
    foreach ($k in $PSBoundParameters.Keys) {
        $v = $PSBoundParameters[$k]
        if ($v -is [System.Management.Automation.SwitchParameter]) { if ($v.IsPresent) { $argList += ('-' + $k) } }
        elseif ($v -is [array]) { $argList += ('-' + $k); $argList += ($v -join ',') }
        elseif ($v -isnot [System.Management.Automation.PSCredential]) { $argList += ('-' + $k); $argList += [string]$v }
    }
    Start-Process -FilePath (Get-RunnerPowerShellPath) -ArgumentList (ConvertTo-ArgumentString $argList)
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function Get-ThemeColor([string] $Hex) { return [System.Drawing.ColorTranslator]::FromHtml($Hex) }

function New-FlatButton([string] $Text, [bool] $Primary) {
    # SQLTriage's colours: primary #15703F, hover #1FA85E; secondary white with a #DCE4E0 line.
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.FlatStyle = 'Flat'
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Height = 34
    $b.Width = 132
    if ($Primary) {
        $b.BackColor = Get-ThemeColor '#15703F'
        $b.ForeColor = [System.Drawing.Color]::White
        $b.FlatAppearance.BorderSize = 0
        $b.FlatAppearance.MouseOverBackColor = Get-ThemeColor '#1FA85E'
        $b.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
        # A flat button keeps its colour when disabled: grey it out so a disabled Run looks disabled.
        $b.Add_EnabledChanged({ param($s, $e) if ($s.Enabled) { $s.BackColor = Get-ThemeColor '#15703F' } else { $s.BackColor = Get-ThemeColor '#B8C4BE' } })
    } else {
        $b.BackColor = [System.Drawing.Color]::White
        $b.ForeColor = Get-ThemeColor '#0D1211'
        $b.FlatAppearance.BorderColor = Get-ThemeColor '#DCE4E0'
        $b.FlatAppearance.BorderSize = 1
        $b.FlatAppearance.MouseOverBackColor = Get-ThemeColor '#F1F5F3'
    }
    return $b
}

function New-PlainLabel([string] $Text, [int] $X, [int] $Y, [int] $W, [int] $H, [string] $Color = '#0D1211', [float] $Size = 9.75, [bool] $Bold = $false) {
    # UseMnemonic off: an & in a name shows as written.
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false
    $l.Text = $Text
    $l.Location = New-Object System.Drawing.Point($X, $Y)
    $l.Size = New-Object System.Drawing.Size($W, $H)
    $l.ForeColor = Get-ThemeColor $Color
    $style = [System.Drawing.FontStyle]::Regular
    if ($Bold) { $style = [System.Drawing.FontStyle]::Bold }
    $l.Font = New-Object System.Drawing.Font('Segoe UI', $Size, $style)
    $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}


$Ui = @{}
$Script:Job = $null
$Script:LastRunDir = ''

$form = New-Object System.Windows.Forms.Form
$form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
$form.AutoScaleMode = 'Dpi'
$form.Text = 'sp_triage' + [char]0x00AE + ' runner - SQLDBA.ORG'
try {
    # The SQLDBA mark as the window's and taskbar's icon. A failure keeps the default icon; it never stops the window.
    $iconStream = New-Object IO.MemoryStream(, [Convert]::FromBase64String($BrandIconPng))
    $form.Icon = [System.Drawing.Icon]::FromHandle((New-Object System.Drawing.Bitmap($iconStream)).GetHicon())
} catch { }
$form.StartPosition = 'CenterScreen'
$form.Size = New-Object System.Drawing.Size(1100, 780)
$form.MinimumSize = New-Object System.Drawing.Size(980, 700)
$form.BackColor = Get-ThemeColor '#F1F5F3'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9.75)
$Ui.Form = $form

# Header band.
$head = New-Object System.Windows.Forms.Panel
$head.Dock = 'Top'; $head.Height = 64; $head.BackColor = Get-ThemeColor '#0D1211'
$head.Controls.Add((New-PlainLabel ('sp_triage' + [char]0x00AE + ' runner') 18 8 420 28 '#FFFFFF' 15 $true))
$head.Controls.Add((New-PlainLabel 'SQLDBA.ORG diagnostic scripts  |  results stay on this computer unless you tick Upload' 20 38 700 20 '#5BE58C' 9))
$ver = New-PlainLabel ('v' + $RunnerVersion) 900 22 180 20 '#C3D0CA' 9
$ver.TextAlign = 'MiddleRight'; $ver.Anchor = 'Top,Right'
$head.Controls.Add($ver)

# Left: servers and sign-in.
$left = New-Object System.Windows.Forms.Panel
$left.Location = New-Object System.Drawing.Point(16, 78); $left.Size = New-Object System.Drawing.Size(330, 470)
$left.Anchor = 'Top,Left,Bottom'; $left.BackColor = [System.Drawing.Color]::White; $left.BorderStyle = 'FixedSingle'
$left.Controls.Add((New-PlainLabel 'SQL Server instances' 12 10 300 20 '#0D1211' 10 $true))
$left.Controls.Add((New-PlainLabel 'One per line, or paste a list (SQL01, SQL02\INST1).' 12 30 305 34 '#4E5D56' 8.75))
$tb = New-Object System.Windows.Forms.TextBox
$tb.Multiline = $true; $tb.ScrollBars = 'Vertical'; $tb.AcceptsReturn = $true; $tb.WordWrap = $false
$tb.Location = New-Object System.Drawing.Point(12, 66); $tb.Size = New-Object System.Drawing.Size(304, 128)
$tb.Anchor = 'Top,Left,Right,Bottom'
$tb.Font = New-Object System.Drawing.Font('Consolas', 10)
$left.Controls.Add($tb); $Ui.Servers = $tb
$btnFind = New-FlatButton 'Find local instances' $false
$btnFind.Width = 170; $btnFind.Location = New-Object System.Drawing.Point(12, 200); $btnFind.Anchor = 'Bottom,Left'
$btnFind.Add_Click({
    # Same list as -AllLocalInstances: running instances on this computer join the box; stopped ones are named, not added.
    $found = Get-RunnerLocalInstances
    $have = Get-ServerListFromText @($Ui.Servers.Text)
    $added = Add-RunnerLocalServers $have $found $null
    $Ui.Servers.Text = ($have -join "`r`n")
    if ($added -gt 0 -and -not $Script:ConnectTimeoutGiven) { $script:ConnectTimeout = 5 }
    $stopped = @($found | Where-Object { -not $_.Running } | ForEach-Object { $_.Server + ' [' + $_.State + ']' })
    $msg = $(if (@($found).Count -eq 0) { 'No SQL Server instance is installed on this computer.' } else { 'Found ' + @($found).Count + ' instance(s); added ' + $added + '. Login timeout: ' + $script:ConnectTimeout + ' s.' })
    if ($stopped.Count -gt 0) { $msg += "`r`n`r`nNot running, left out: " + ($stopped -join ', ') }
    [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, $msg, 'sp_triage runner')
})
$left.Controls.Add($btnFind); $Ui.Find = $btnFind

$y = 246
$lblSign = New-PlainLabel 'Sign in' 12 $y 300 20 '#0D1211' 10 $true
$lblSign.Anchor = 'Bottom,Left'; $left.Controls.Add($lblSign)
$rbWin = New-Object System.Windows.Forms.RadioButton
$rbWin.Text = 'Windows authentication (' + $env:USERDOMAIN + '\' + $env:USERNAME + ')'; $rbWin.Checked = $true
$rbWin.Location = New-Object System.Drawing.Point(12, ($y + 22)); $rbWin.Size = New-Object System.Drawing.Size(310, 22); $rbWin.UseMnemonic = $false; $rbWin.Anchor = 'Bottom,Left'
$rbSql = New-Object System.Windows.Forms.RadioButton
$rbSql.Text = 'SQL login'; $rbSql.Location = New-Object System.Drawing.Point(12, ($y + 44)); $rbSql.Size = New-Object System.Drawing.Size(120, 22); $rbSql.Anchor = 'Bottom,Left'
$lblUser = New-PlainLabel 'Login' 30 ($y + 72) 70 20 '#4E5D56' 9
$tbUser = New-Object System.Windows.Forms.TextBox; $tbUser.Location = New-Object System.Drawing.Point(100, ($y + 69)); $tbUser.Size = New-Object System.Drawing.Size(214, 24)
$lblPass = New-PlainLabel 'Password' 30 ($y + 100) 70 20 '#4E5D56' 9
$tbPass = New-Object System.Windows.Forms.TextBox; $tbPass.Location = New-Object System.Drawing.Point(100, ($y + 97)); $tbPass.Size = New-Object System.Drawing.Size(214, 24); $tbPass.UseSystemPasswordChar = $true
$rbEntra = New-Object System.Windows.Forms.RadioButton
$rbEntra.Text = 'Entra ID (MFA, sign in with a code)'; $rbEntra.Location = New-Object System.Drawing.Point(12, ($y + 124)); $rbEntra.Size = New-Object System.Drawing.Size(310, 22)
$tip = New-Object System.Windows.Forms.ToolTip
$tip.SetToolTip($rbEntra, 'Shows a web address and a code: sign in there with your MFA. The sign-in talks only to Microsoft''s sign-in service; no data leaves this computer. The token stays in memory.')
foreach ($c in @($rbWin, $rbSql, $lblUser, $tbUser, $lblPass, $tbPass, $rbEntra)) { $c.Anchor = 'Bottom,Left'; $left.Controls.Add($c) }
$cbEnc = New-Object System.Windows.Forms.CheckBox; $cbEnc.Text = 'Encrypt the connection'; $cbEnc.Checked = $true
$cbEnc.Location = New-Object System.Drawing.Point(12, ($y + 154)); $cbEnc.Size = New-Object System.Drawing.Size(300, 22)
$cbTrust = New-Object System.Windows.Forms.CheckBox; $cbTrust.Text = 'Trust the server certificate (as SSMS can)'; $cbTrust.Checked = $true
$cbTrust.Location = New-Object System.Drawing.Point(12, ($y + 178)); $cbTrust.Size = New-Object System.Drawing.Size(310, 22)
foreach ($c in @($cbEnc, $cbTrust)) { $c.Anchor = 'Bottom,Left'; $left.Controls.Add($c) }
$Ui.SqlAuth = $rbSql; $Ui.EntraAuth = $rbEntra; $Ui.User = $tbUser; $Ui.Pass = $tbPass; $Ui.Encrypt = $cbEnc; $Ui.Trust = $cbTrust
$setAuth = { $on = $Ui.SqlAuth.Checked; $Ui.User.Enabled = $on; $Ui.Pass.Enabled = $on }
$rbSql.Add_CheckedChanged($setAuth); $rbWin.Add_CheckedChanged($setAuth); $rbEntra.Add_CheckedChanged($setAuth); & $setAuth
if ($SqlLogin -ne '') { $rbSql.Checked = $true; $tbUser.Text = $SqlLogin }
elseif ($EntraMfa) { $rbEntra.Checked = $true }

# Right: scripts, options, and what will happen.
$right = New-Object System.Windows.Forms.Panel
$right.Location = New-Object System.Drawing.Point(358, 78); $right.Size = New-Object System.Drawing.Size(710, 470)
$right.Anchor = 'Top,Left,Right,Bottom'; $right.BackColor = [System.Drawing.Color]::White; $right.BorderStyle = 'FixedSingle'
$right.Controls.Add((New-PlainLabel 'What to run' 12 8 300 20 '#0D1211' 10 $true))
$rbInst = New-Object System.Windows.Forms.RadioButton
$rbInst.Text = 'Install the procedures where needed and run the scripts ticked below'; $rbInst.Checked = (-not $ReadOnly)
$rbInst.Location = New-Object System.Drawing.Point(12, 28); $rbInst.Size = New-Object System.Drawing.Size(684, 22); $rbInst.Anchor = 'Top,Left,Right'
$rbRo = New-Object System.Windows.Forms.RadioButton
$rbRo.Text = 'Read-only: ' + $CorpusCount + ' SQLTriage checks as plain queries, plus the as-built facts. Creates NOTHING.'; $rbRo.Checked = [bool]$ReadOnly
$rbRo.Location = New-Object System.Drawing.Point(12, 50); $rbRo.Size = New-Object System.Drawing.Size(684, 22); $rbRo.Anchor = 'Top,Left,Right'
$right.Controls.Add($rbInst); $right.Controls.Add($rbRo); $Ui.ModeInstall = $rbInst; $Ui.ModeRead = $rbRo
if ($CorpusCount -lt 1) { $rbRo.Checked = $false; $rbRo.Enabled = $false; $rbRo.Text = 'Read-only checks: not in this runner (SQLTriage check packs are licensed to each client).' }
$clb = New-Object System.Windows.Forms.CheckedListBox
$clb.CheckOnClick = $true; $clb.BorderStyle = 'None'; $clb.IntegralHeight = $false
$clb.Location = New-Object System.Drawing.Point(28, 76); $clb.Size = New-Object System.Drawing.Size(668, 104); $clb.Anchor = 'Top,Left,Right'
$Ui.ScriptIds = New-Object System.Collections.Generic.List[string]
$Ui.ScriptTexts = New-Object System.Collections.Generic.List[string]
foreach ($b in ($Bundle | Sort-Object { $_.Order })) {
    $st = $b.Title + '   -   ' + (ConvertFrom-RunnerToken $b.ObjectText)
    [void]$clb.Items.Add($st, [bool]$b.Default)
    $Ui.ScriptIds.Add($b.Id); $Ui.ScriptTexts.Add($st)
}
$setScriptTexts = {
    # The list names where each procedure goes: master.dbo, or the database and schema typed below.
    $db = $Ui.TargetDb.Text.Trim(); $sc = $Ui.TargetSchema.Text.Trim()
    if ($db -eq '') { $db = 'master' }; if ($sc -eq '') { $sc = 'dbo' }
    for ($i = 0; $i -lt $Ui.ScriptTexts.Count; $i++) {
        $nt = $Ui.ScriptTexts[$i].Replace('master.dbo.', $db + '.' + $sc + '.')
        if ([string]$Ui.Scripts.Items[$i] -ne $nt) { $on = $Ui.Scripts.GetItemChecked($i); $Ui.Scripts.Items[$i] = $nt; $Ui.Scripts.SetItemChecked($i, $on) }
    }
}
if ($Scripts) {
    # The same resolution as the worker: 'a,b' in one string, short ids ('sp_triage'), and the procedures they need.
    $pre = @()
    try { $pre = @(Get-RunnerSelection $Scripts | ForEach-Object { $_.Id }) } catch { }
    if ($pre.Count -gt 0) { for ($i = 0; $i -lt $Ui.ScriptIds.Count; $i++) { $clb.SetItemChecked($i, ($pre -contains $Ui.ScriptIds[$i])) } }
}
$right.Controls.Add($clb); $Ui.Scripts = $clb
function New-OptionBox([string] $Text, [int] $Y, [bool] $On) {
    $c = New-Object System.Windows.Forms.CheckBox
    $c.Text = $Text; $c.UseMnemonic = $false; $c.Checked = $On
    $c.Location = New-Object System.Drawing.Point(28, $Y); $c.Size = New-Object System.Drawing.Size(668, 21); $c.Anchor = 'Top,Left,Right'
    return $c
}
$cbUpd = New-OptionBox 'Update existing procedures (replace every one with the bundled version)' 184 ([bool]$UpdateExisting)
$cbUpdOld = New-OptionBox 'Update procedures that differ from the bundled version (older, or changed); keep newer ones' 205 ([bool]$UpdateOutdated)
$cbPack = New-OptionBox 'Pack: run bundled copies under run-tagged names, then remove them (yours stay untouched)' 226 ([bool]$Pack)
$cbRem = New-OptionBox 'Remove procedures after the run (only the procedures and tables this run created)' 247 ([bool]$RemoveAfter)
$cbAnon = New-OptionBox 'Anonymise names (sp_triage hides server, database and login names; every file says Instance 1, 2, ...)' 268 ([bool]$Anonymise)
$cbLatest = New-OptionBox 'Use latest results already on the server (a script whose results table has rows is not run again)' 289 ([bool]$UseLatest)
$cbUp = New-OptionBox 'Upload results to SQLDBA.ORG with this file:' 310 ([bool]$Upload)
$cbUp.Size = New-Object System.Drawing.Size(330, 21); $cbUp.Anchor = 'Top,Left'
$tbUp = New-Object System.Windows.Forms.TextBox; $tbUp.Location = New-Object System.Drawing.Point(362, 309); $tbUp.Size = New-Object System.Drawing.Size(250, 24); $tbUp.Anchor = 'Top,Left,Right'; $tbUp.Text = $UploadTokenFile
$btnUp = New-Object System.Windows.Forms.Button; $btnUp.Text = 'Choose...'; $btnUp.Location = New-Object System.Drawing.Point(618, 308); $btnUp.Size = New-Object System.Drawing.Size(78, 26); $btnUp.Anchor = 'Top,Right'
$btnUp.Add_Click({
    $d = New-Object System.Windows.Forms.OpenFileDialog
    $d.Title = 'The upload file from SQLDBA.ORG'; $d.Filter = 'Upload file (*.txt;*.sas)|*.txt;*.sas|All files (*.*)|*.*'
    if ($d.ShowDialog($Ui.Form) -eq 'OK') { $Ui.UploadFile.Text = $d.FileName }
    $d.Dispose()
})
foreach ($c in @($cbUpd, $cbUpdOld, $cbPack, $cbRem, $cbAnon, $cbLatest, $cbUp, $tbUp, $btnUp)) { $right.Controls.Add($c) }
$Ui.UploadOn = $cbUp; $Ui.UploadFile = $tbUp; $Ui.UploadBrowse = $btnUp
$Ui.Update = $cbUpd; $Ui.UpdOld = $cbUpdOld; $Ui.Pack = $cbPack; $Ui.Remove = $cbRem; $Ui.Anon = $cbAnon; $Ui.Latest = $cbLatest
$lblDb = New-PlainLabel 'Install into database' 28 340 140 20 '#4E5D56' 9
$tbDb = New-Object System.Windows.Forms.TextBox; $tbDb.Location = New-Object System.Drawing.Point(168, 337); $tbDb.Size = New-Object System.Drawing.Size(150, 24); $tbDb.Text = $TargetDatabase
$lblSc = New-PlainLabel 'schema' 330 340 52 20 '#4E5D56' 9
$tbSc = New-Object System.Windows.Forms.TextBox; $tbSc.Location = New-Object System.Drawing.Point(384, 337); $tbSc.Size = New-Object System.Drawing.Size(110, 24); $tbSc.Text = $TargetSchema
$lblTgt = New-PlainLabel '(must exist; default master / dbo)' 502 340 200 20 '#4E5D56' 8.75
foreach ($c in @($lblDb, $tbDb, $lblSc, $tbSc, $lblTgt)) { $right.Controls.Add($c) }
$Ui.TargetDb = $tbDb; $Ui.TargetSchema = $tbSc
$right.Controls.Add((New-PlainLabel 'What will happen (press Check servers first: Run is enabled after a check that passes)' 12 367 684 20 '#0D1211' 10 $true))
$lv = New-Object System.Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $false; $lv.HeaderStyle = 'Nonclickable'; $lv.BorderStyle = 'FixedSingle'
$lv.Location = New-Object System.Drawing.Point(12, 389); $lv.Size = New-Object System.Drawing.Size(684, 69); $lv.Anchor = 'Top,Left,Right,Bottom'
[void]$lv.Columns.Add('Server', 120); [void]$lv.Columns.Add('Script', 160); [void]$lv.Columns.Add('Object', 250); [void]$lv.Columns.Add('What happens', 600)
$right.Controls.Add($lv); $Ui.Plan = $lv

# Progress, log and buttons.
$track = New-Object System.Windows.Forms.Panel
$track.Location = New-Object System.Drawing.Point(16, 558); $track.Size = New-Object System.Drawing.Size(1052, 8); $track.Anchor = 'Bottom,Left,Right'; $track.BackColor = Get-ThemeColor '#DCE4E0'
$fill = New-Object System.Windows.Forms.Panel
$fill.Location = New-Object System.Drawing.Point(0, 0); $fill.Size = New-Object System.Drawing.Size(0, 8); $fill.BackColor = Get-ThemeColor '#15703F'
$track.Controls.Add($fill); $Ui.Track = $track; $Ui.Fill = $fill
$status = New-PlainLabel 'Ready. Type the instance names, then press Check servers. Run is enabled after a check that passes.' 16 570 1052 20 '#4E5D56' 9
$status.Anchor = 'Bottom,Left,Right'; $Ui.Status = $status
$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'; $log.WordWrap = $false
$log.BackColor = Get-ThemeColor '#0D1211'; $log.ForeColor = Get-ThemeColor '#E2EAE6'; $log.Font = New-Object System.Drawing.Font('Consolas', 9)
$log.Location = New-Object System.Drawing.Point(16, 592); $log.Size = New-Object System.Drawing.Size(1052, 92); $log.Anchor = 'Bottom,Left,Right'
$Ui.Log = $log
$btnCheck = New-FlatButton 'Check servers' $false
$btnRun = New-FlatButton 'Run' $true; $btnRun.Enabled = $false; $btnRun.BackColor = Get-ThemeColor '#B8C4BE'
$btnCancel = New-FlatButton 'Cancel' $false; $btnCancel.Enabled = $false
$btnOpen = New-FlatButton 'Open results' $false; $btnOpen.Enabled = $false
$bx = 1068
foreach ($b in @($btnOpen, $btnCancel, $btnRun, $btnCheck)) { $bx -= ($b.Width + 10); $b.Location = New-Object System.Drawing.Point(($bx + 10), 694); $b.Anchor = 'Bottom,Right' }
$Ui.Check = $btnCheck; $Ui.Run = $btnRun; $Ui.Cancel = $btnCancel; $Ui.Open = $btnOpen
$form.Controls.AddRange(@($head, $left, $right, $track, $status, $log, $btnCheck, $btnRun, $btnCancel, $btnOpen))
if ($ServerList) { $tb.Text = ((Get-ServerListFromText $ServerList) -join "`r`n") }
elseif ($ServerListFile -ne '') { $tb.Text = ((Get-ServerListFromText (Get-Content -LiteralPath $ServerListFile -Encoding UTF8)) -join "`r`n") }
# Grow the window after the layout: the anchored panels, the server box and the plan list take the extra height.
$form.MinimumSize = New-Object System.Drawing.Size(980, 800)
$form.Size = New-Object System.Drawing.Size(1100, 880)

# Run is enabled only after a Check servers that passed for exactly what is on screen now: any change to the servers,
# the sign-in, the scripts or an option greys it out again.
$Script:Validated = $false
$Script:UiLoading = $true
function Set-UiValidated([bool] $Ok) {
    $Script:Validated = $Ok
    $Ui.Run.Enabled = $Ok -and $null -eq $Script:Job
}
$invalidate = {
    if ($Script:UiLoading -or $null -ne $Script:Job) { return }
    if ($Script:Validated) { $Ui.Status.Text = 'Changed since the last check: press Check servers again before Run.' }
    Set-UiValidated $false
}
$setMode = {
    $ro = $Ui.ModeRead.Checked
    $pk = $Ui.Pack.Checked
    $Ui.Scripts.Enabled = -not $ro
    foreach ($c in @($Ui.Anon, $Ui.Pack, $Ui.TargetDb, $Ui.TargetSchema)) { $c.Enabled = -not $ro }
    foreach ($c in @($Ui.Update, $Ui.UpdOld, $Ui.Remove, $Ui.Latest)) { $c.Enabled = -not $ro -and -not $pk }
    if ($pk) { $Ui.Remove.Checked = $true; $Ui.Latest.Checked = $false }
    if ($ro) { $Ui.UploadOn.Checked = $false }
    $Ui.UploadOn.Enabled = -not $ro
    $Ui.UploadFile.Enabled = $Ui.UploadOn.Checked -and -not $ro; $Ui.UploadBrowse.Enabled = $Ui.UploadFile.Enabled
}
$tb.Add_TextChanged($invalidate); $tbUp.Add_TextChanged($invalidate); $tbDb.Add_TextChanged($invalidate); $tbSc.Add_TextChanged($invalidate); $tbDb.Add_TextChanged($setScriptTexts); $tbSc.Add_TextChanged($setScriptTexts); & $setScriptTexts; $tbUser.Add_TextChanged($invalidate)
$clb.Add_ItemCheck($invalidate)
foreach ($c in @($rbInst, $rbRo, $cbUpd, $cbUpdOld, $cbPack, $cbRem, $cbAnon, $cbLatest, $cbUp, $rbWin, $rbSql, $rbEntra, $cbEnc, $cbTrust)) { $c.Add_CheckedChanged($invalidate) }
foreach ($c in @($rbInst, $rbRo, $cbPack, $cbUp)) { $c.Add_CheckedChanged($setMode) }
& $setMode
$Script:UiLoading = $false

function Add-UiLog([string] $Text) {
    if ($Text -eq '') { return }
    $Ui.Log.AppendText($Text.Replace("`r`n", "`n").Replace("`n", "`r`n"))
}

function Set-UiBusy([bool] $Busy) {
    foreach ($c in @($Ui.Check, $Ui.Servers, $Ui.Find, $Ui.Scripts, $Ui.Update, $Ui.UpdOld, $Ui.Pack, $Ui.Remove, $Ui.Anon, $Ui.Latest, $Ui.UploadOn, $Ui.UploadFile, $Ui.UploadBrowse, $Ui.TargetDb, $Ui.TargetSchema, $Ui.ModeInstall, $Ui.ModeRead, $Ui.SqlAuth, $Ui.EntraAuth, $Ui.Encrypt, $Ui.Trust)) { $c.Enabled = -not $Busy }
    $Ui.Run.Enabled = (-not $Busy) -and $Script:Validated
    $Ui.Cancel.Enabled = $Busy
    $Ui.Cancel.Text = 'Cancel'
    if (-not $Busy) { & $setAuth; & $setMode } else { $Ui.User.Enabled = $false; $Ui.Pass.Enabled = $false }
}

function Get-UiSelectedIds {
    $ids = @()
    for ($i = 0; $i -lt $Ui.ScriptIds.Count; $i++) { if ($Ui.Scripts.GetItemChecked($i)) { $ids += $Ui.ScriptIds[$i] } }
    return , $ids
}

function Start-UiJob([string] $Kind, [string] $CleanupState = '', [string] $CleanupDir = '') {
    $servers = Get-ServerListFromText @($Ui.Servers.Text)
    if ($Kind -ne 'cleanup' -and $servers.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Type at least one SQL Server instance name.', 'sp_triage runner'); return }
    $ids = Get-UiSelectedIds
    $ro = $Ui.ModeRead.Checked
    if ($Kind -ne 'cleanup' -and -not $ro) {
        $tdb = $Ui.TargetDb.Text.Trim(); $tsc = $Ui.TargetSchema.Text.Trim()
        if ($tdb -eq '') { $tdb = 'master' }; if ($tsc -eq '') { $tsc = 'dbo' }
        $why = Test-RunnerTargetName $tdb $tsc
        if ($why -ne '') { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, $why, 'sp_triage runner'); return }
    }
    $up = ($Kind -ne 'cleanup' -and -not $ro -and $Ui.UploadOn.Checked)
    if ($up -and $Ui.UploadFile.Text.Trim() -eq '') { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Choose the upload file SQLDBA.ORG sent you, or untick "Upload results to SQLDBA.ORG".', 'sp_triage runner'); return }
    if ($Kind -ne 'cleanup' -and -not $ro -and $ids.Count -eq 0) { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Tick at least one script.', 'sp_triage runner'); return }
    if ($Ui.SqlAuth.Checked -and ($Ui.User.Text.Trim() -eq '' -or $Ui.Pass.Text -eq '')) { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Type the SQL login and its password, or choose Windows authentication.', 'sp_triage runner'); return }
    if (-not $PSCommandPath) { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Save this runner as a .ps1 file and start it from the file.', 'sp_triage runner'); return }
    if ($CleanupDir -ne '') { $dir = $CleanupDir }
    else {
        $dir = Join-Path ([IO.Path]::GetTempPath()) ('SQLDBA-Runner-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
        [void](New-Item -ItemType Directory -Path $dir)
        [IO.File]::WriteAllLines((Join-Path $dir 'servers.txt'), [string[]]$servers, (New-Object Text.UTF8Encoding($false)))
    }
    $a = @('-NoProfile', '-NonInteractive') + @(Get-RunnerPolicyArguments) + @('-File', $PSCommandPath, '-JobDir', $dir)
    if ($Kind -eq 'cleanup') { $a += @('-CleanupStateFile', $CleanupState) }
    else {
        $a += @('-ServerListFile', (Join-Path $dir 'servers.txt'), '-QueryTimeout', [string]$QueryTimeout, '-ConnectTimeout', [string]$ConnectTimeout)
        if ($Kind -eq 'plan') { $a += @('-PlanOnly', '-OutputRoot', (Join-Path $dir 'plan')) }
        elseif ($OutputRoot -ne '') { $a += @('-OutputRoot', $OutputRoot) }
        if ($ro) { $a += @('-ReadOnly', '-CheckTimeout', [string]$CheckTimeout) }
        else {
            $a += @('-Scripts', ($ids -join ','))
            if ($tdb -ne 'master') { $a += @('-TargetDatabase', $tdb) }
            if ($tsc -ne 'dbo') { $a += @('-TargetSchema', $tsc) }
            if ($Ui.Pack.Checked) { $a += '-Pack' }
            else {
                if ($Ui.Update.Checked) { $a += '-UpdateExisting' }
                if ($Ui.UpdOld.Checked) { $a += '-UpdateOutdated' }
                if ($Ui.Remove.Checked) { $a += '-RemoveAfter' }
                if ($Ui.Latest.Checked) { $a += '-UseLatest' }
            }
            if ($Ui.Anon.Checked) { $a += '-Anonymise' }
            if ($up) { $a += @('-Upload', '-UploadTokenFile', $Ui.UploadFile.Text.Trim()) }
        }
    }
    if (-not $Ui.Encrypt.Checked) { $a += '-NoEncrypt' }
    if (-not $Ui.Trust.Checked) { $a += '-NoTrustServerCertificate' }
    $sqlAuth = $Ui.SqlAuth.Checked
    if ($sqlAuth) { $a += @('-SqlLogin', $Ui.User.Text.Trim(), '-PasswordStdinBase64') }
    elseif ($Ui.EntraAuth.Checked) {
        $a += '-EntraMfa'
        if ($EntraTenant -ne '') { $a += @('-EntraTenant', $EntraTenant) }
        if ($EntraClientId -ne '') { $a += @('-EntraClientId', $EntraClientId) }
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Get-RunnerPowerShellPath
    $psi.Arguments = ConvertTo-ArgumentString $a
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $sqlAuth
    $p = [System.Diagnostics.Process]::Start($psi)
    if ($sqlAuth) {
        # Base64 of the UTF-8 password. Under a UTF-8 console this pipe starts with a byte-order mark (.NET writes it
        # when the pipe opens); the worker reads the bytes and drops anything before the base64 text.
        $p.StandardInput.WriteLine([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Ui.Pass.Text)))
        $p.StandardInput.Close()
    }
    $Script:Job = @{ Proc = $p; Dir = $dir; Kind = $Kind; Offset = 0; ThenRun = $false; Stopping = $false; Cancelled = $false; RunDir = ''; WasStopped = $false; Upload = $up }
    Set-UiBusy $true
    if ($Kind -eq 'plan') { $Ui.Plan.Items.Clear(); $Ui.Status.Text = 'Checking the servers (read only)...' }
    elseif ($Kind -eq 'run') { $Ui.Status.Text = 'Running...' }
    else { $Ui.Status.Text = 'Putting settings back after Stop now...' }
    $Ui.Fill.Width = 0
    $timer.Start()
}

function Read-UiJobOutput {
    $j = $Script:Job
    $path = Join-Path $j.Dir 'job.log'
    if (Test-Path -LiteralPath $path) {
        try {
            $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            try {
                if ($fs.Length -gt $j.Offset) {
                    [void]$fs.Seek($j.Offset, [IO.SeekOrigin]::Begin)
                    $buf = New-Object byte[] ($fs.Length - $j.Offset)
                    $n = $fs.Read($buf, 0, $buf.Length)
                    $j.Offset += $n
                    Add-UiLog ((New-Object Text.UTF8Encoding($false)).GetString($buf, 0, $n))
                }
            } finally { $fs.Dispose() }
        } catch { }
    }
    $sp = Join-Path $j.Dir 'status.json'
    if (Test-Path -LiteralPath $sp) {
        try {
            $sfs = New-Object IO.FileStream($sp, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            try { $st = (New-Object IO.StreamReader($sfs, (New-Object Text.UTF8Encoding($false)))).ReadToEnd() | ConvertFrom-Json } finally { $sfs.Dispose() }
            $pct = [Math]::Min(1.0, [double]$st.Done / [Math]::Max(1, [double]$st.Total))
            $Ui.Fill.Width = [int]($Ui.Track.Width * $pct)
            if ($st.Text) { $Ui.Status.Text = $st.Text }
            return $st
        } catch { }
    }
    return $null
}

function Show-UiPlan([string] $RunDir) {
    $Ui.Plan.BeginUpdate()
    $Ui.Plan.Items.Clear()
    $m = $null
    try { $m = [IO.File]::ReadAllText((Join-Path $RunDir 'manifest.json'), (New-Object Text.UTF8Encoding($false))) | ConvertFrom-Json } catch { }
    $counts = @{ Create = 0; Replace = 0; Keep = 0; NoConnect = 0; Failed = 0; Skip = 0; Outdated = 0; Reuse = 0; Query = 0; OutdatedList = (New-Object System.Collections.Generic.List[string]); AdviceList = (New-Object System.Collections.Generic.List[string]); Read = ($null -ne $m); Servers = 0 }
    if ($null -ne $m) {
        $counts.Servers = @($m.servers).Count
        foreach ($s in $m.servers) {
            if (-not $s.connected) {
                $it = New-Object System.Windows.Forms.ListViewItem($s.server)
                [void]$it.SubItems.Add('-'); [void]$it.SubItems.Add('-'); [void]$it.SubItems.Add('could not connect: nothing will run on this server (see the log)')
                $it.ForeColor = Get-ThemeColor '#B42318'
                [void]$Ui.Plan.Items.Add($it); $counts.NoConnect++
                continue
            }
            if (@($s.plan).Count -eq 0) {
                # Connected, but the check itself failed: no plan, so nothing may run there.
                $it = New-Object System.Windows.Forms.ListViewItem($s.server)
                [void]$it.SubItems.Add('-'); [void]$it.SubItems.Add('-'); [void]$it.SubItems.Add('the check FAILED on this server (see the log)')
                $it.ForeColor = Get-ThemeColor '#B42318'
                [void]$Ui.Plan.Items.Add($it); $counts.Failed++
                continue
            }
            foreach ($r in $s.plan) {
                $it = New-Object System.Windows.Forms.ListViewItem($s.server)
                [void]$it.SubItems.Add($r.script); [void]$it.SubItems.Add([string]$r.object); [void]$it.SubItems.Add($r.text)
                if ($r.action -eq 'Create') { $it.ForeColor = Get-ThemeColor '#15703F'; $counts.Create++ }
                elseif ($r.action -eq 'Replace') { $it.ForeColor = Get-ThemeColor '#9A5408'; $counts.Replace++ }
                elseif ($r.action -eq 'Keep') { $counts.Keep++ }
                elseif ($r.action -eq 'Skip') { $it.ForeColor = Get-ThemeColor '#B42318'; $counts.Skip++ }
                elseif ($r.action -eq 'Outdated') {
                    $it.ForeColor = Get-ThemeColor '#7A4E00'; $counts.Outdated++; $counts.OutdatedList.Add(($s.server + ': ' + [string]$r.object))
                    if (-not [string]::IsNullOrEmpty([string]$r.advice)) { $counts.AdviceList.Add(($s.server + ': ' + [string]$r.object + "`r`n    " + [string]$r.advice)) }
                }
                elseif ($r.action -eq 'Reuse') { $it.ForeColor = Get-ThemeColor '#1D5FA8'; $counts.Reuse++ }
                elseif ($r.action -eq 'Query') { $counts.Query++ }
                elseif ($r.action -eq 'NotApplicable') { $it.ForeColor = Get-ThemeColor '#4E5D56' }
                else { $it.ForeColor = Get-ThemeColor '#4E5D56' }
                [void]$Ui.Plan.Items.Add($it)
            }
        }
    }
    $Ui.Plan.AutoResizeColumns([System.Windows.Forms.ColumnHeaderAutoResizeStyle]::ColumnContent)
    $Ui.Plan.EndUpdate()
    return $counts
}

function Show-UiUpdateAdvice($Counts) {
    # The second dialog (Adrian 2026-12-19): updating stays opt-in, but running on an older sp_triage is advised against.
    # Returns 'Update' or 'Keep'. Closing the window is Keep.
    $list = @($Counts.AdviceList | Select-Object -First 6) -join "`r`n"
    if ($Counts.AdviceList.Count -gt 6) { $list += "`r`n... and " + ($Counts.AdviceList.Count - 6) + ' more (see the list)' }
    $txt = 'Recommended: update sp_triage before this run. The copy on these servers is an older version than the one in this runner:' + "`r`n`r`n" + $list + "`r`n`r`n" +
           'Update: replace the procedure on these servers with the one in this runner, then run. Its results tables are kept.'
    if ($Counts.Outdated -gt $Counts.AdviceList.Count) { $txt += ' This ticks "Update procedures that differ", so the other procedures shown in brown are replaced too.' }
    $txt += "`r`n" + 'Keep the old one: change nothing; this run uses the older sp_triage as it is.'
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'sp_triage runner: update recommended'
    $d.Font = New-Object System.Drawing.Font('Segoe UI', 9.75)
    $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
    $d.StartPosition = 'CenterParent'; $d.BackColor = [System.Drawing.Color]::White
    $d.ClientSize = New-Object System.Drawing.Size(640, 330)
    $tx = New-Object System.Windows.Forms.TextBox
    $tx.Multiline = $true; $tx.ReadOnly = $true; $tx.BorderStyle = 'None'; $tx.BackColor = [System.Drawing.Color]::White; $tx.ScrollBars = 'Vertical'
    $tx.Location = New-Object System.Drawing.Point(18, 16); $tx.Size = New-Object System.Drawing.Size(604, 250); $tx.Text = $txt; $tx.TabStop = $false
    $bu = New-FlatButton 'Update' $true; $bu.Location = New-Object System.Drawing.Point(330, 280); $bu.Width = 140
    $bk = New-FlatButton 'Keep the old one' $false; $bk.Location = New-Object System.Drawing.Point(482, 280); $bk.Width = 140
    $bu.DialogResult = [System.Windows.Forms.DialogResult]::Yes; $bk.DialogResult = [System.Windows.Forms.DialogResult]::No
    $d.Controls.AddRange(@($tx, $bu, $bk)); $d.CancelButton = $bk
    if ($TestAnswer -ne '') {
        # Test hook: save the dialog as shown, then press the named button.
        $Script:AdviceTest = @{ Form = $d; Button = $(if ($TestAnswer -eq 'Update') { $bu } else { $bk }); Timer = (New-Object System.Windows.Forms.Timer) }
        $Script:AdviceTest.Timer.Interval = 1500
        $Script:AdviceTest.Timer.Add_Tick({
            $Script:AdviceTest.Timer.Stop()
            if ($ScreenshotPath -ne '') {
                $f = $Script:AdviceTest.Form
                $bmp = New-Object System.Drawing.Bitmap($f.Width, $f.Height)
                try { $f.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $f.Width, $f.Height))); $bmp.Save(($ScreenshotPath -replace '\.png$', '') + '-advice.png', [System.Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
            }
            $Script:AdviceTest.Button.PerformClick()
        })
        $d.Add_Shown({ $Script:AdviceTest.Timer.Start() })
    }
    Add-UiLog ($txt + "`r`n")
    $Script:InDialog = $true
    try { $r = $d.ShowDialog($Ui.Form) } finally { $Script:InDialog = $false; $d.Dispose() }
    if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { Add-UiLog ("Update chosen: checking again with ""Update procedures that differ"" ticked.`r`n"); return 'Update' }
    Add-UiLog ("Keep the old one chosen: the older sp_triage stays and runs as it is.`r`n")
    return 'Keep'
}

function Complete-UiJob {
    $j = $Script:Job
    $st = Read-UiJobOutput
    $timer.Stop()
    $code = $j.Proc.ExitCode
    $runDir = ''
    if ($null -ne $st) { $runDir = [string]$st.RunDir }
    $Script:Job = $null
    Set-UiBusy $false
    if (-not (Test-Path -LiteralPath (Join-Path $j.Dir 'job.log'))) {
        # The worker never started: under AllSigned an untrusted publisher prompt cannot be answered in a hidden
        # process, or the policy refused the file.
        $why = 'The worker process ended (exit code ' + $code + ') before it started. Two common causes: PowerShell asks whether to run software from this publisher (start the runner again and choose [A] Always run), or the execution policy does not allow scripts (see Get-ExecutionPolicy -List). Or run it from a PowerShell window with -NoGui. Nothing was run.'
        Add-UiLog ($why + "`r`n"); $Ui.Status.Text = 'The worker could not start. See the log.'
        [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, $why, 'sp_triage runner')
        if ($j.Kind -eq 'cleanup') { $Ui.Status.Text = 'The clean-up could not start: server settings may NOT be put back. The record is in ' + $j.Dir }
        else { Remove-Item -LiteralPath $j.Dir -Recurse -Force -ErrorAction SilentlyContinue }
        return
    }
    if ($j.Kind -eq 'plan') {
        $sent = @(Get-Content -LiteralPath (Join-Path $j.Dir 'servers.txt') -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -ne '' }).Count
        $c = $null
        if ($runDir -ne '') { $c = Show-UiPlan $runDir }
        $Ui.Status.Text = 'Checked. Green = will be created, orange = will be replaced, brown = an update is available, blue = latest results reused, black = left in place, red = will not run.' + $(if ($null -ne $c -and $c.NoConnect -gt 0) { ' ' + $c.NoConnect + ' server(s) could not be reached.' } else { '' })
        Remove-Item -LiteralPath $j.Dir -Recurse -Force -ErrorAction SilentlyContinue
        if ($j.Cancelled -or (($null -eq $st -or -not $st.Finished) -and $code -ne 0)) { $Ui.Status.Text = 'Check stopped. Nothing was run.'; return }
        if ($null -eq $c -or -not $c.Read -or $c.Servers -ne $sent -or $c.Failed -gt 0 -or ($code -ne 0 -and $code -ne 1 -and $code -ne 4)) {
            $Ui.Status.Text = 'Check finished with errors (see the log). Nothing was run. Run stays greyed out until a check passes.'
            return
        }
        if ($c.NoConnect -ge $c.Servers) { $Ui.Status.Text = 'No server could be reached. Run stays greyed out until a check passes.'; return }
        Set-UiValidated $true
        if (-not $j.ThenRun -and $c.Outdated -gt 0 -and -not $Ui.UpdOld.Checked -and -not $Ui.Update.Checked -and -not $Ui.Pack.Checked) {
            # The version check: procedures already there that are older than (or differ from) the bundled copy.
            $list = @($c.OutdatedList | Select-Object -First 8) -join "`r`n"
            if ($c.OutdatedList.Count -gt 8) { $list += "`r`n... and " + ($c.OutdatedList.Count - 8) + ' more (see the list)' }
            $q = $c.Outdated.ToString() + ' procedure(s) already on these servers are older than, or differ from, the version in this runner:' + "`r`n`r`n" + $list + "`r`n`r`n" +
                 'Yes: UPDATE them in place (replace them with the bundled version).' + "`r`n" +
                 'No: leave them, and run the bundled copies SIDE BY SIDE (Pack: run-tagged names, removed after the run; yours are not touched or called).' + "`r`n" +
                 'Cancel: leave them; the run uses the copies already there.'
            $ans = [System.Windows.Forms.MessageBox]::Show($Ui.Form, $q, 'sp_triage runner: updates available', 'YesNoCancel', 'Question')
            if ($ans -eq 'Yes') { $Ui.UpdOld.Checked = $true; Start-UiJob 'plan'; return }
            if ($ans -eq 'No') { $Ui.Pack.Checked = $true; Start-UiJob 'plan'; return }
            $Ui.Status.Text = 'Checked. The procedures already there stay as they are and are the ones that run. Run is enabled.'
        }
        if ($j.ThenRun -and $c.AdviceList.Count -gt 0 -and -not $Ui.UpdOld.Checked -and -not $Ui.Update.Checked -and -not $Ui.Pack.Checked -and -not $Ui.ModeRead.Checked) {
            if ((Show-UiUpdateAdvice $c) -eq 'Update') {
                $Ui.UpdOld.Checked = $true
                Start-UiJob 'plan'
                if ($null -ne $Script:Job) { $Script:Job.ThenRun = $true }
                return
            }
        }
        if ($j.ThenRun) {
            $msg = 'Ready to run on the servers listed under "What will happen".' + "`r`n`r`n" +
                   'Objects to CREATE: ' + $c.Create + "`r`n" + 'Procedures to REPLACE: ' + $c.Replace + "`r`n" + 'Left in place: ' + $c.Keep + "`r`n"
            if ($c.Outdated -gt 0) { $msg += 'Older procedures left in place (they run as they are): ' + $c.Outdated + "`r`n" }
            if ($c.Reuse -gt 0) { $msg += 'Scripts NOT re-run (latest results on the server are used): ' + $c.Reuse + "`r`n" }
            if ($Ui.ModeRead.Checked) { $msg = 'Ready to run READ-ONLY on the servers listed under "What will happen": the corpus checks and the as-built facts, as plain queries. Nothing is created or changed on the server.' + "`r`n" }
            if ($c.NoConnect -gt 0) { $msg += 'Servers that could not be reached (skipped): ' + $c.NoConnect + "`r`n" }
            if ($c.Skip -gt 0) { $msg += 'Scripts that will NOT run (red rows): ' + $c.Skip + "`r`n" }
            if ($Ui.ModeRead.Checked) { $msg += "`r`n" + 'Server settings are read before and after the run and compared; nothing is put back because nothing is changed.' }
            elseif ($Ui.Pack.Checked) { $msg += "`r`n" + 'Server settings are recorded before the run and put back after it.' + "`r`n" + 'PACK: the run-tagged procedures and tables are removed after the run.' }
            else { $msg += "`r`n" + 'Server settings are recorded before the run and put back after it.' }
            if ($Ui.ModeRead.Checked -or $Ui.Pack.Checked) { }
            elseif ($Ui.Remove.Checked) { $msg += "`r`n" + 'What this run creates is removed after the run.' } else { $msg += "`r`n" + 'Nothing is removed after the run (tick "Remove procedures after the run" for that).' }
            if ($Ui.UploadOn.Checked -and -not $Ui.ModeRead.Checked) {
                $msg += "`r`n`r`n" + 'UPLOAD is ticked: after the run, ' + $(if ($Ui.Anon.Checked) { 'the anonymised sp_triage results are' } else { 'the sp_triage, sp_Blitz and quickview CSVs are' }) + ' sent to SQLDBA.ORG.'
            } else { $msg += "`r`n`r`n" + 'Nothing is uploaded.' }
            $msg += "`r`n`r`n" + 'Run now?'
            if ($TestAnswer -ne '') { Add-UiLog ($msg + "`r`n(test hook: answered Yes)`r`n"); Start-UiJob 'run' }
            elseif ([System.Windows.Forms.MessageBox]::Show($Ui.Form, $msg, 'sp_triage runner', 'YesNo', 'Question') -eq 'Yes') { Start-UiJob 'run' }
        }
        return
    }
    if ($j.Kind -eq 'run') {
        $Script:LastRunDir = $runDir
        $Ui.Open.Enabled = ($runDir -ne '' -and (Test-Path -LiteralPath $runDir))
        $Ui.Fill.Width = $Ui.Track.Width
        $txt = 'Finished.'
        if ($code -eq 0 -and $j.Upload) { $txt = 'Finished: every script ran and the results were sent to SQLDBA.ORG. Results: ' + $runDir + '.zip' }
        elseif ($code -eq 0) { $txt = 'Finished: every script ran. Results: ' + $runDir + '.zip' }
        elseif ($code -eq 7) { $txt = 'Finished, but the UPLOAD to SQLDBA.ORG FAILED for at least one file (see the log): send the zip another way, or run again. Results: ' + $runDir + '.zip' }
        elseif ($code -eq 6) { $txt = 'Finished, but a server setting could NOT be put back: check it by hand (see the log). Results: ' + $runDir }
        elseif ($code -eq 5) { $txt = 'Cancelled. Settings were put back. Results so far: ' + $runDir }
        elseif ($code -eq 4) { $txt = 'No server could be reached. See the log.' }
        else { $txt = 'Finished with errors (see the log). Results: ' + $runDir }
        $Ui.Status.Text = $txt
        # A state file left behind means the worker did not finish its own clean-up (Stop now, a crash, or settings it
        # could not put back): run the clean-up for it now.
        if (@(Get-ChildItem -LiteralPath $j.Dir -Filter 'cleanup-state*.json').Count -gt 0) {
            Start-UiJob 'cleanup' $j.Dir $j.Dir
            if ($null -ne $Script:Job) { $Script:Job.RunDir = $runDir; $Script:Job.Offset = $j.Offset; $Script:Job.WasStopped = ($j.Stopping -or $code -eq 5) }
            return
        }
    }
    if ($j.Kind -eq 'cleanup') {
        $lead = 'Finished, and a second try'
        if ($j.WasStopped) { $lead = 'Stopped, and the clean-up' }
        if ($code -eq 0) { $Ui.Status.Text = $lead + ' put the server settings back and checked them (see the log).' }
        else {
            $left = @(Get-ChildItem -LiteralPath $j.Dir -Filter 'cleanup-state*.json')
            $where = $j.Dir
            if ($left.Count -gt 0 -and $j.RunDir -and (Test-Path -LiteralPath $j.RunDir)) { foreach ($f in $left) { Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $j.RunDir $f.Name) -Force }; $where = $j.RunDir }
            $Ui.Status.Text = $lead + ' could NOT put every server setting back: check them by hand (see the log). The record is in ' + $where
            [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, $Ui.Status.Text, 'sp_triage runner', 'OK', 'Warning')
            if ($where -eq $j.Dir) { return }
        }
    }
    Remove-Item -LiteralPath $j.Dir -Recurse -Force -ErrorAction SilentlyContinue
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 250
$timer.Add_Tick({
    if ($null -eq $Script:Job) { $timer.Stop(); return }
    if ($Script:Job.Proc.HasExited) { Complete-UiJob } else { [void](Read-UiJobOutput) }
})

$btnCheck.Add_Click({ Start-UiJob 'plan' })
$btnRun.Add_Click({ Start-UiJob 'plan'; if ($null -ne $Script:Job) { $Script:Job.ThenRun = $true } })
$btnCancel.Add_Click({
    $j = $Script:Job
    if ($null -eq $j) { return }
    if ($j.Kind -eq 'cleanup') { [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'The clean-up is putting server settings back. Wait for it to finish.', 'sp_triage runner'); return }
    if ($j.Kind -ne 'run') { $j.Cancelled = $true; try { $j.Proc.Kill() } catch { }; return }
    if (-not (Test-Path -LiteralPath (Join-Path $j.Dir 'cancel'))) {
        [IO.File]::WriteAllText((Join-Path $j.Dir 'cancel'), 'cancel')
        $Ui.Status.Text = 'Cancelling: the run stops after the current step, then puts the settings back.'
        $Ui.Cancel.Text = 'Stop now'
        return
    }
    $q = 'Stop the run immediately? The current query is ended on the server. Settings are then put back by a clean-up step.'
    if ([System.Windows.Forms.MessageBox]::Show($Ui.Form, $q, 'sp_triage runner', 'YesNo', 'Warning') -eq 'Yes') {
        $j.Stopping = $true
        try { $j.Proc.Kill() } catch { }
    }
})
$btnOpen.Add_Click({ if ($Script:LastRunDir -ne '') { Start-Process -FilePath 'explorer.exe' -ArgumentList (ConvertTo-ArgumentString @($Script:LastRunDir)) } })
$form.Add_FormClosing({
    param($s, $e)
    if ($null -ne $Script:Job -and -not $AutoClose) {
        [void][System.Windows.Forms.MessageBox]::Show($Ui.Form, 'Work is still running. Press Cancel and wait until it has stopped (settings are put back at the end).', 'sp_triage runner')
        $e.Cancel = $true
    }
})

function Save-UiShot([string] $Path) {
    $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
    try { $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height))); $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
}

if ($ScreenshotPath -ne '' -or $AutoClose -or $AutoPlan -or $TestAnswer -ne '') {
    # Test hooks: start the plan, then save the window and close.
    $Script:TestTimer = New-Object System.Windows.Forms.Timer
    $Script:TestTimer.Interval = 500
    $Script:TestStage = 0
    $Script:TestTimer.Add_Tick({
        if ($Script:TestStage -eq 0) {
            $Script:TestStage = 1
            if ($TestAnswer -ne '') { Start-UiJob 'plan'; if ($null -ne $Script:Job) { $Script:Job.ThenRun = $true } }
            elseif ($AutoPlan) { Start-UiJob 'plan' }
            return
        }
        if ($null -ne $Script:Job -or $Script:InDialog) { return }
        $Script:TestTimer.Stop()
        if ($ScreenshotPath -ne '') { Save-UiShot $ScreenshotPath }
        if ($AutoClose) { $form.Close() }
    })
    $form.Add_Shown({ $Script:TestTimer.Start() })
}

Add-UiLog ('sp_triage runner ' + $RunnerVersion + '. Scripts from ' + $BundleSource + '. Nothing is uploaded unless you tick Upload; results go to Documents\SQLDBA-Runner.' + "`r`n")
[void]$form.ShowDialog()
exit 0

# SIG # Begin signature block
# MIIoTgYJKoZIhvcNAQcCoIIoPzCCKDsCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDkrSCHfxKDBjSL
# Sa6+M/ZQqgC7ykp6NA1UzOH6k75EZaCCDPgwggY3MIIEH6ADAgECAhBNCqGd6cYB
# /GU2yWPQ23qFMA0GCSqGSIb3DQEBCwUAMFYxCzAJBgNVBAYTAlBMMSEwHwYDVQQK
# ExhBc3NlY28gRGF0YSBTeXN0ZW1zIFMuQS4xJDAiBgNVBAMTG0NlcnR1bSBDb2Rl
# IFNpZ25pbmcgMjAyMSBDQTAeFw0yNjEwMjQwNjQwNDNaFw0yNzEwMjQwNjQwNDJa
# MF0xCzAJBgNVBAYTAk5aMREwDwYDVQQIDAhBdWNrbGFuZDERMA8GA1UEBwwIQXVj
# a2xhbmQxEzARBgNVBAoMClNRTERCQS5PUkcxEzARBgNVBAMMClNRTERCQS5PUkcw
# ggGiMA0GCSqGSIb3DQEBAQUAA4IBjwAwggGKAoIBgQDlPQ6IHI3TAR5bh/HpuU8E
# DXazwW38ZIhVEUhuZ8/Qfoc/zLJROknOeW9Y5nlNIlIEfAZDCwR3CtNJW2NmxZAm
# cRG/oYp8zl9N2reBhPKpxwmEMC5+PIjK8hwmdwXfeDbIg8+CW79Xq914jFBl75FJ
# AzJhpkwYT/c3cv+WX41p46eIe7s2HeNTP/6AnnSJF6GHVh48bzmdvhP6P720bVy6
# yJMmp9UwLlhmjeBs2h90k3VLhBybEC32DW63pog+lhl91cWSlJXqNEmvszWlbSfH
# XFKGxNUUVp269WSPD6bUjCaHzTO8rv4Dt0LUJ+nkWahLDaYrQyZYWun5cLtuvJcV
# cyjX9sY8AUzJ4uAY2CDcWfNsX4k8n0eA96IthZg+lM70HovVR6rKvI2yL8tf6ciL
# J5T4ZXg5tAmiDwcLtX1FhPSblwzoeV17KecQeZXyuPXJWbX23WkQOeYjbHWEa8FO
# cIvrtg+AmQOpiA5zyI2cporiYPPf+9Fd2InhvlrBlisCAwEAAaOCAXgwggF0MAwG
# A1UdEwEB/wQCMAAwPQYDVR0fBDYwNDAyoDCgLoYsaHR0cDovL2Njc2NhMjAyMS5j
# cmwuY2VydHVtLnBsL2Njc2NhMjAyMS5jcmwwcwYIKwYBBQUHAQEEZzBlMCwGCCsG
# AQUFBzABhiBodHRwOi8vY2NzY2EyMDIxLm9jc3AtY2VydHVtLmNvbTA1BggrBgEF
# BQcwAoYpaHR0cDovL3JlcG9zaXRvcnkuY2VydHVtLnBsL2Njc2NhMjAyMS5jZXIw
# HwYDVR0jBBgwFoAU3XRdTADbe5+gdMqxbvc8wDLAcM0wHQYDVR0OBBYEFHTxB+cl
# VJkBKl4/WPaRAu6pe9vRMEsGA1UdIAREMEIwCAYGZ4EMAQQBMDYGCyqEaAGG9ncC
# BQEEMCcwJQYIKwYBBQUHAgEWGWh0dHBzOi8vd3d3LmNlcnR1bS5wbC9DUFMwEwYD
# VR0lBAwwCgYIKwYBBQUHAwMwDgYDVR0PAQH/BAQDAgeAMA0GCSqGSIb3DQEBCwUA
# A4ICAQBZSx79l+Slr2EOMhFzPpRaW3qx1nu5gkyI+As46qxiR+7Bj4P6phfODaAI
# m14t/IG0wmbayQkmoV5xyizNBa58S4xIAKfvsms6nNw29gnPufpM6tNublk7CIDD
# SB59ZvHizxldBkRvvZP6J7Le2tdjGvp3IAbBALvqPB/vxTU34a7qk/uKeumJuGOg
# m6QrI3T5jTyxcfGK0v6B3pz0HNA8dGBRvhy/GYCMEuCHQUxZk9oVyXpUI28XMxXJ
# 5JYGI8GWdHOfLe/Y8Dnr8zyQOR+vGipv7p4hxeTZqYugZKkOq+kMn122ZfQZr9Mt
# afiVaak9ifJ2zlYk5txnomuynMUm4BEiUmTFizBhY4JlDfgZ+AHNKWAKarCDsD8t
# G+3BBa6RUfbOMJQcDGGOsUktmq1qToXFrTRjsHjdRLB1sO2umQish36impwoRqNf
# 6sQBGw1ACWR0bONV0sxydN0dHI+I3nsAVvpB57jXVDfJ9diS75e/iYfcCHNhVz0h
# r3v5V9Z/s+uAgmSnKQPhID310ZIGdz+aHcboK2VTkPXT/JfU1ktAcQbqiR4RRHwL
# ITcrH2EfVRJVCGmEMnHSpWHqQ1Om47EIHAxadtHtreTsTfAmFIngv/nVBsIPA332
# xqwE98wwhfU2+IH30CFD8uIIsSMUYOkdkJpSCoDFvya3rf5npDCCBrkwggShoAMC
# AQICEQCZo4AKJlU7ZavcboSms+o5MA0GCSqGSIb3DQEBDAUAMIGAMQswCQYDVQQG
# EwJQTDEiMCAGA1UEChMZVW5pemV0byBUZWNobm9sb2dpZXMgUy5BLjEnMCUGA1UE
# CxMeQ2VydHVtIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MSQwIgYDVQQDExtDZXJ0
# dW0gVHJ1c3RlZCBOZXR3b3JrIENBIDIwHhcNMjEwNTE5MDUzMjE4WhcNMzYwNTE4
# MDUzMjE4WjBWMQswCQYDVQQGEwJQTDEhMB8GA1UEChMYQXNzZWNvIERhdGEgU3lz
# dGVtcyBTLkEuMSQwIgYDVQQDExtDZXJ0dW0gQ29kZSBTaWduaW5nIDIwMjEgQ0Ew
# ggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQCdI88EMCM7wUYs5zNzPmNd
# enW6vlxNur3rLfi+5OZ+U3iZIB+AspO+CC/bj+taJUbMbFP1gQBJUzDUCPx7BNLg
# id1TyztVLn52NKgxxu8gpyTr6EjWyGzKU/gnIu+bHAse1LCitX3CaOE13rbuHbtr
# xF2tPU8f253QgX6eO8yTbGps1Mg+yda3DcTsOYOhSYNCJiL+5wnjZ9weoGRtvFgM
# HtJg6i671OPXIciiHO4Lwo2p9xh/tnj+JmCQEn5QU0NxzrOiRna4kjFaA9ZcwSaG
# 7WAxeC/xoZSxF1oK1UPZtKVt+yrsGKqWONoK6f5EmBOAVEK2y4ATDSkb34UD7JA3
# 2f+Rm0wsr5ajzftDhA5mBipVZDjHpwzv8bTKzCDUSUuUmPo1govD0RwFcTtMXcfJ
# tm1i+P2UNXadPyYVKRxKQATHN3imsfBiNRdN5kiVVeqP55piqgxOkyt+HkwIA4gb
# mSc3hD8ke66t9MjlcNg73rZZlrLHsAIV/nJ0mmgSjBI/TthoGJDydekOQ2tQD2Du
# p/+sKQptalDlui59SerVSJg8gAeV7N/ia4mrGoiez+SqV3olVfxyLFt3o/OQOnBm
# jhKUANoKLYlKmUpKEFI0PfoT8Q1W/y6s9LTI6ekbi0igEbFUIBE8KDUGfIwnisEk
# Bw5KcBZ3XwnHmfznwlKo8QIDAQABo4IBVTCCAVEwDwYDVR0TAQH/BAUwAwEB/zAd
# BgNVHQ4EFgQU3XRdTADbe5+gdMqxbvc8wDLAcM0wHwYDVR0jBBgwFoAUtqFUOQLD
# oD+Oirz61PgcptE6Dv0wDgYDVR0PAQH/BAQDAgEGMBMGA1UdJQQMMAoGCCsGAQUF
# BwMDMDAGA1UdHwQpMCcwJaAjoCGGH2h0dHA6Ly9jcmwuY2VydHVtLnBsL2N0bmNh
# Mi5jcmwwbAYIKwYBBQUHAQEEYDBeMCgGCCsGAQUFBzABhhxodHRwOi8vc3ViY2Eu
# b2NzcC1jZXJ0dW0uY29tMDIGCCsGAQUFBzAChiZodHRwOi8vcmVwb3NpdG9yeS5j
# ZXJ0dW0ucGwvY3RuY2EyLmNlcjA5BgNVHSAEMjAwMC4GBFUdIAAwJjAkBggrBgEF
# BQcCARYYaHR0cDovL3d3dy5jZXJ0dW0ucGwvQ1BTMA0GCSqGSIb3DQEBDAUAA4IC
# AQB1iFgP5Y9QKJpTnxDsQ/z0O23JmoZifZdEOEmQvo/79PQg9nLF/GJe6ZiUBEyD
# BHMtFRK0mXj3Qv3gL0sYXe+PPMfwmreJHvgFGWQ7XwnfMh2YIpBrkvJnjwh8gIlN
# lUl4KENTK5DLqsYPEtRQCw7R6p4s2EtWyDDr/M58iY2UBEqfUU/ujR9NuPyKk0bE
# cEi62JGxauFYzZ/yld13fHaZskIoq2XazjaD0pQkcQiIueL0HKiohS6XgZuUtCKA
# 7S6CHttZEsObQJ1j2s0urIDdqF7xaXFVaTHKtAuMfwi0jXtF3JJphrJfc+FFILgC
# bX/uYBPBlbBIP4Ht4xxk2GmfzMn7oxPITpigQFJFWuzTMUUgdRHTxaTSKRJ/6Uh7
# ki/pFjf9sUASWgxT69QF9Ki4JF5nBIujxZ2sOU9e1HSCJwOfK07t5nnzbs1LbHuA
# IGJsRJiQ6HX/DW1XFOlXY1rc9HufFhWU+7Uk+hFkJsfzqBz3pRO+5aI6u5abI4Qw
# s4YaeJH7H7M8X/YNoaArZbV4Ql+jarKsE0+8XvC4DJB+IVcvC9Ydqahi09mjQse4
# fxfef0L7E3hho2O3bLDM6v60rIRUCi2fJT2/IRU5ohgyTch4GuYWefSBsp5NPJh4
# QRTP9DC3gc5QEKtbrTY0Ka87Web7/zScvLmvQBm8JDFpDjGCGqwwghqoAgEBMGow
# VjELMAkGA1UEBhMCUEwxITAfBgNVBAoTGEFzc2VjbyBEYXRhIFN5c3RlbXMgUy5B
# LjEkMCIGA1UEAxMbQ2VydHVtIENvZGUgU2lnbmluZyAyMDIxIENBAhBNCqGd6cYB
# /GU2yWPQ23qFMA0GCWCGSAFlAwQCAQUAoHwwEAYKKwYBBAGCNwIBDDECMAAwGQYJ
# KoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYKKwYBBAGCNwIBCzEOMAwGCisGAQQB
# gjcCARUwLwYJKoZIhvcNAQkEMSIEIBIEv9CepIN/+H5DTp2hkOKZf8sKZixxnc1J
# oXwu5COKMA0GCSqGSIb3DQEBAQUABIIBgLjoZrqQSf5SGdC01aQH6N+PZcT/dd52
# hAqX5OqcPoawxYPskcYKsC0FMNx9B+VZJuV5IFe77AE+4zxfuS5QIY5gT7GvbdXw
# urB7KWGR8mCtbGB9j0Os+6J/faUfwGu6OWF1cZ1rFrONwTVHd/YcOSVNVpm7urmv
# 6tf5UfVhCKfnvabL1I9EP/8TGlR9jMEto9iRvzyvLMh7SkAme7zEC0NQYs9Pc0wY
# wa1t4MRsvJoGfUCrGrT85ZZv1+ZFeDz2gf2mj5BCTBkgkNJufDQZrSlG8RpLVYhT
# 7WeCLtbd86I1tu+GVrKcTgW6q9Rq2HsTmrFhvYAn549Rz75nvcN0jJlK+s2VtJ5D
# lzlV2LrownYgztY7GW4aMr2bWn0YBJbXmSVtVd/y0NoFnJLM/+Y9UnaI/qAczCrX
# w46Whx3NjVQ3YhIknY5kVARl6GlpJqboWHHEVeTVxAx+Ci7JisFB6HkIxV8g8k8B
# UH9aLLIcqmxCNRQinGGaR3eJLLCI3eElPaGCGBUwghgRBgorBgEEAYI3AwMBMYIY
# ATCCF/0GCSqGSIb3DQEHAqCCF+4wghfqAgEDMQ0wCwYJYIZIAWUDBAICMIHOBgsq
# hkiG9w0BCRABBKCBvgSBuzCBuAIBAQYLKoRoAYb2dwIFAQswMTANBglghkgBZQME
# AgEFAAQgaM15NDYXCFhK/k8Ymk0D8bJhh25z2dPmjAyR5vHN/7UCBwqofHnfSnkY
# DzIwMjYxMjE5MDkzNzEwWjADAgEBoFSkUjBQMQswCQYDVQQGEwJQTDEhMB8GA1UE
# CgwYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEuMR4wHAYDVQQDDBVDZXJ0dW0gVGlt
# ZXN0YW1wIDIwMjagghMQMIIGgjCCBGqgAwIBAgIQKPB3wRw2vf5fdDJHcCcuAzAN
# BgkqhkiG9w0BAQwFADBWMQswCQYDVQQGEwJQTDEhMB8GA1UEChMYQXNzZWNvIERh
# dGEgU3lzdGVtcyBTLkEuMSQwIgYDVQQDExtDZXJ0dW0gVGltZXN0YW1waW5nIDIw
# MjEgQ0EwHhcNMjYwMzExMDczNDU0WhcNMzYwMjI3MDczNDU0WjBQMQswCQYDVQQG
# EwJQTDEhMB8GA1UECgwYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEuMR4wHAYDVQQD
# DBVDZXJ0dW0gVGltZXN0YW1wIDIwMjYwggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAw
# ggIKAoICAQC4vc3wcPsSNdoYthfbjUATTkk5EyItd37odw4lsmyOd/dmwXycOrTu
# 8w7O1Kj/63o1X+MRU1N1zTj7LjhZD+UjxbJ1sJ91SS/jYTYbLro72LELWkJ7zaNc
# JOOq3k4MLNS/DhRHSmsYMqk+MzkMfNZi8DWUqlzVPUa2/aACViReDMnc/gtXm7tA
# 9Pr4DN7agEPE1NtN36oCgj6iHR5aGhah/XskfvLZ6ZstoZ5zefWTrZrLh3kcH+Yk
# zoZYX9Hf6qqrizkiBj4BlS9R4+VwVKMdjhO7UEa/pf8cTWy+jrsATuAGthG7sWIN
# +3KV7+Ytv5Uy+DQEgf3bn/VuH4wN0aPhj/mwueJ9jmIjNwqvM/dno8fBeR1jtnuP
# ++XgveQfbTMP3qu9dPRg8ltvtrreQZ9KPDFyUxEZMsrLVm6nJ1JKJgPe6n4gwsL6
# VrjjHX0zpLF3vUvsQ8TiWgm4sk4r4D7pcXE/rX0E0Vwa+VMLT73PiDZ2nzhIpc1R
# wNdbb/qR3Mpa8sQXNPHFIoX/7bapGUtG5sd1cUGsvLqIWk6dP/xAgPb2BludUinS
# TCYV7ysiHQS8vFmDXIU7fMkSE7/QHcYPSahro4fk5z9W1t2kIxbZRJe0s4DXiPDl
# QPwiQFllLkU9wLvU6DqR8v35a65J4TeIXhMO/+iCzL+B0rI9GGeKLQIDAQABo4IB
# UDCCAUwwdQYIKwYBBQUHAQEEaTBnMDsGCCsGAQUFBzAChi9odHRwOi8vc3ViY2Eu
# cmVwb3NpdG9yeS5jZXJ0dW0ucGwvY3RzY2EyMDIxLmNlcjAoBggrBgEFBQcwAYYc
# aHR0cDovL3N1YmNhLm9jc3AtY2VydHVtLmNvbTAfBgNVHSMEGDAWgBS+VAIvv0Bs
# c0POrAklTp5DRBru4DAMBgNVHRMBAf8EAjAAMDkGA1UdHwQyMDAwLqAsoCqGKGh0
# dHA6Ly9zdWJjYS5jcmwuY2VydHVtLnBsL2N0c2NhMjAyMS5jcmwwFgYDVR0lAQH/
# BAwwCgYIKwYBBQUHAwgwDgYDVR0PAQH/BAQDAgeAMCIGA1UdIAQbMBkwCAYGZ4EM
# AQQCMA0GCyqEaAGG9ncCBQELMB0GA1UdDgQWBBQjOWooq5oSp6Sn8h/5RZq/jf6C
# AzANBgkqhkiG9w0BAQwFAAOCAgEAZv6Tm6wL3k6mBTwkrYcTVcAR01uE37gUGNih
# gnTJR+gC41T2H9lwETRjE10nEdCUNv3Ni8S6aBx4UcMRX93fd9w4RUteua2I+oj0
# kCpuNa3PQDKUwozHZmotWivaPO9KTs08y0YVhVSMZvuUH/reFec9eLT6FLAFnX0S
# g9Wc7833uQB5RPa8TmXBkTolC8bNxHX+2SfEWSNI8w/Y7o9qBF9l0uwVSrjQitVt
# IdZo2qb9NvMqqPFLWYef9SG+PGMqfPAQ2EoYeT0hlFLkubWF1X3HbiDwXtz3TU2E
# WHU+VTcZMC4IzMyHK/+kh9n3oxSQ45wsY71y7mqxKyYPyHSPoV3RiAQ1Thr9c65B
# eJLaELxWSKeQyAGIdBsMlIXPO6qp+VGmE49vosogQ0jYe2hgq5LgJ6oO0Ie364V/
# kITBnifUqS6Zxu+qjfOYS8o72EeoEWIi04/BuH8Y6leNNP27j8NKwaPciWcqv/HB
# nQjizzmH/aqXn03K2SnjvaYPlCR8fFAAW2k6os0cZvLFEhMnHHAghYSIrdwCP98B
# rkjgA3ogOu+jXEO/nbD9OGL873Te6U2TcoOu9lqQQyXYNHiLR5eMqJrzXiDlodar
# OEKjlukyPDnLIuLkg0y6K8S1A5wU8CkM86cXdWFHLRIEYd9kdCfRZBZHhK7iVPeE
# ZYxa9bgwgga5MIIEoaADAgECAhEA5/9pxzs1zkuRJth0fGilhzANBgkqhkiG9w0B
# AQwFADCBgDELMAkGA1UEBhMCUEwxIjAgBgNVBAoTGVVuaXpldG8gVGVjaG5vbG9n
# aWVzIFMuQS4xJzAlBgNVBAsTHkNlcnR1bSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0
# eTEkMCIGA1UEAxMbQ2VydHVtIFRydXN0ZWQgTmV0d29yayBDQSAyMB4XDTIxMDUx
# OTA1MzIwN1oXDTM2MDUxODA1MzIwN1owVjELMAkGA1UEBhMCUEwxITAfBgNVBAoT
# GEFzc2VjbyBEYXRhIFN5c3RlbXMgUy5BLjEkMCIGA1UEAxMbQ2VydHVtIFRpbWVz
# dGFtcGluZyAyMDIxIENBMIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA
# 6RIfBDXtuV16xaaVQb6KZX9Od9FtJXXTZo7b+GEof3+3g0ChWiKnO7R4+6MfrvLy
# LCWZa6GpFHjEt4t0/GiUQvnkLOBRdBqr5DOvlmTvJJs2X8ZmWgWJjC7PBZLYBWAs
# 8sJl3kNXxBMX5XntjqWx1ZOuuXl0R4x+zGGSMzZ45dpvB8vLpQfZkfMC/1tL9KYy
# jU+htLH68dZJPtzhqLBVG+8ljZ1ZFilOKksS79epCeqFSeAUm2eMTGpOiS3gfLM6
# yvb8Bg6bxg5yglDGC9zbr4sB9ceIGRtCQF1N8dqTgM/dSViiUgJkcv5dLNJeWxGC
# qJYPgzKlYZTgDXfGIeZpEFmjBLwURP5ABsyKoFocMzdjrCiFbTvJn+bD1kq78qZU
# gAQGGtd6zGJ88H4NPJ5Y2R4IargiWAmv8RyvWnHr/VA+2PrrK9eXe5q7M88YRdST
# q9TKbqdnITUgZcjjm4ZUjteq8K331a4P0s2in0p3UubMEYa/G5w6jSWPUzchGLwW
# KYBfeSu6dIOC4LkeAPvmdZxSB1lWOb9HzVWZoM8Q/blaP4LWt6JxjkI9yQsYGMdC
# qwl7uMnPUIlcExS1mzXRxUowQref/EPaS7kYVaHHQrp4XB7nTEtQhkP0Z9Puz/n8
# zIFnUSnxDof4Yy650PAXSYmK2TcbyDoTNmmt8xAxzcMCAwEAAaOCAVUwggFRMA8G
# A1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYEFL5UAi+/QGxzQ86sCSVOnkNEGu7gMB8G
# A1UdIwQYMBaAFLahVDkCw6A/joq8+tT4HKbROg79MA4GA1UdDwEB/wQEAwIBBjAT
# BgNVHSUEDDAKBggrBgEFBQcDCDAwBgNVHR8EKTAnMCWgI6Ahhh9odHRwOi8vY3Js
# LmNlcnR1bS5wbC9jdG5jYTIuY3JsMGwGCCsGAQUFBwEBBGAwXjAoBggrBgEFBQcw
# AYYcaHR0cDovL3N1YmNhLm9jc3AtY2VydHVtLmNvbTAyBggrBgEFBQcwAoYmaHR0
# cDovL3JlcG9zaXRvcnkuY2VydHVtLnBsL2N0bmNhMi5jZXIwOQYDVR0gBDIwMDAu
# BgRVHSAAMCYwJAYIKwYBBQUHAgEWGGh0dHA6Ly93d3cuY2VydHVtLnBsL0NQUzAN
# BgkqhkiG9w0BAQwFAAOCAgEAuJNZd8lMFf2UBwigp3qgLPBBk58BFCS3Q6aJDf3T
# ISoytK0eal/JyCB88aUEd0wMNiEcNVMbK9j5Yht2whaknUE1G32k6uld7wcxHmw6
# 7vUBY6pSp8QhdodY4SzRRaZWzyYlviUpyU4dXyhKhHSncYJfa1U75cXxCe3sTp9u
# TBm3f8Bj8LkpjMUSVTtMJ6oEu5JqCYzRfc6nnoRUgwz/GVZFoOBGdrSEtDN7mZgc
# ka/tS5MI47fALVvN5lZ2U8k7Dm/hTX8CWOw0uBZloZEW4HB0Xra3qE4qzzq/6M8g
# yoU/DE0k3+i7bYOrOk/7tPJg1sOhytOGUQ30PbG++0FfJioDuOFhj99b151SqFlS
# aRQYz74y/P2XJP+cF19oqozmi0rRTkfyEJIvhIZ+M5XIFZttmVQgTxfpfJwMFFEo
# QrSrklOxpmSygppsUDJEoliC05vBLVQ+gMZyYaKvBJ4YxBMlKH5ZHkRdloRYlUDp
# lk8GUa+OCMVhpDSQurU6K1ua5dmZftnvSSz2H96UrQDzA6DyiI1V3ejVtvn2azVA
# Xg6NnjmuRZ+wa7Pxy0H3+V4K4rOTHlG3VYA6xfLsTunCz72T6Ot4+tkrDYOeaU1p
# PX1CBfYj6EW2+ELq46GP8KCNUQDirWLU4nOmgCat7vN0SD6RlwUiSsMeCiQDmZwg
# wrUwggXJMIIEsaADAgECAhAbtY8lKt8jAEkoya49fu0nMA0GCSqGSIb3DQEBDAUA
# MH4xCzAJBgNVBAYTAlBMMSIwIAYDVQQKExlVbml6ZXRvIFRlY2hub2xvZ2llcyBT
# LkEuMScwJQYDVQQLEx5DZXJ0dW0gQ2VydGlmaWNhdGlvbiBBdXRob3JpdHkxIjAg
# BgNVBAMTGUNlcnR1bSBUcnVzdGVkIE5ldHdvcmsgQ0EwHhcNMjEwNTMxMDY0MzA2
# WhcNMjkwOTE3MDY0MzA2WjCBgDELMAkGA1UEBhMCUEwxIjAgBgNVBAoTGVVuaXpl
# dG8gVGVjaG5vbG9naWVzIFMuQS4xJzAlBgNVBAsTHkNlcnR1bSBDZXJ0aWZpY2F0
# aW9uIEF1dGhvcml0eTEkMCIGA1UEAxMbQ2VydHVtIFRydXN0ZWQgTmV0d29yayBD
# QSAyMIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAvfl4+ObVgAxknYYb
# lmRnPyI6HnUBfe/7XGeMycxca6mR5rlC5SBLm9qbe7mZXdmbgEvXhEArJ9PoujC7
# Pgkap0mV7ytAJMKXx6fumyXvqAoAl4Vaqp3cKcniNQfrcE1K1sGzVrihQTib0fsx
# f4/gX+GxPw+OFklg1waNGPmqJhCrKtPQ0WeNG0a+RzDVLnLRxWPa52N5RH5LYySJ
# hi40PylMUosqp8DikSiJucBb+R3Z5yet/5oCl8HGUJKbAiy9qbk0WQq/hEr/3/6z
# n+vZnuCYI+yma3cWKtvMrTscpIfcRnNeGWJoRVfkkIJCu0LW8GHgwaM9ZqNd9Bju
# iMmNF0UpmTJ1AjHuKSbIawLmtWJFfzcVWiNoidQ+3k4nsPBADLxNF8tNorMe0AZa
# 3faTz1d1mfX6hhpneLO/lv403L3nUlbls+V1e9dBkQXcXWnjlQ1DufyDljmVe2yA
# Wk8TcsbXfSl6RLpSpCrVQUYJIP4ioLZbMI28iQzV13D4h1L92u+sUS4Hs07+0Ana
# cO+Y+lbmbdu1V0vc5SwlFcieLnhO+NqcnoYsylfzGuXIkosagpZ6w7xQEmnYDlpG
# izrrJvojybawgb5CAKT41v4wLsfSRvbljnX98sy50IdbzAYQYLuDNbdeZ95H7JlI
# 8aShFf6tjGKOOVVPORa5sWOd/7cCAwEAAaOCAT4wggE6MA8GA1UdEwEB/wQFMAMB
# Af8wHQYDVR0OBBYEFLahVDkCw6A/joq8+tT4HKbROg79MB8GA1UdIwQYMBaAFAh2
# zcsH/yT2xc3tu5C84oQ3RnX3MA4GA1UdDwEB/wQEAwIBBjAvBgNVHR8EKDAmMCSg
# IqAghh5odHRwOi8vY3JsLmNlcnR1bS5wbC9jdG5jYS5jcmwwawYIKwYBBQUHAQEE
# XzBdMCgGCCsGAQUFBzABhhxodHRwOi8vc3ViY2Eub2NzcC1jZXJ0dW0uY29tMDEG
# CCsGAQUFBzAChiVodHRwOi8vcmVwb3NpdG9yeS5jZXJ0dW0ucGwvY3RuY2EuY2Vy
# MDkGA1UdIAQyMDAwLgYEVR0gADAmMCQGCCsGAQUFBwIBFhhodHRwOi8vd3d3LmNl
# cnR1bS5wbC9DUFMwDQYJKoZIhvcNAQEMBQADggEBAFHCoVgWIhCL/IYx1MIy01z4
# S6Ivaj5N+KsIHu3V6PrnCA3st8YeDrJ1BXqxC/rXdGoABh+kzqrya33YEcARCNQO
# TWHFOqj6seHjmOriY/1B9ZN9DbxdkjuRmmW60F9MvkyNaAMQFtXx0ASKhTP5N+db
# LiZpQjy6zbzUeulNndrnQ/tjUoCFBMQllVXwfqefAcVbKPjgzoZwpic7Ofs4LphT
# ZSJ1Ldf23SIikZbr3WjtP6MZl9M7JYjsNhI9qX7OAo0FmpKnJ25FspxihjcNpDOO
# 16hO0EoXQ0zF8ads0h5YbBRRfopUofbvn3l6XYGaFpAP4bvxSgD5+d2+7arszgox
# ggPvMIID6wIBATBqMFYxCzAJBgNVBAYTAlBMMSEwHwYDVQQKExhBc3NlY28gRGF0
# YSBTeXN0ZW1zIFMuQS4xJDAiBgNVBAMTG0NlcnR1bSBUaW1lc3RhbXBpbmcgMjAy
# MSBDQQIQKPB3wRw2vf5fdDJHcCcuAzANBglghkgBZQMEAgIFAKCCAVYwGgYJKoZI
# hvcNAQkDMQ0GCyqGSIb3DQEJEAEEMBwGCSqGSIb3DQEJBTEPFw0yNjEyMTkwOTM3
# MTBaMDcGCyqGSIb3DQEJEAIvMSgwJjAkMCIEIIW+kOEK0kONfMkotq9IsJqyCBd8
# 7PiwEmxY05EFJcQ8MD8GCSqGSIb3DQEJBDEyBDDNbnDPpGtB9U6eGaLpHoZAnTiM
# b9w9PeQfxSVtTlEl0RLW475yUCgv/vn0joXU/Z0wgZ8GCyqGSIb3DQEJEAIMMYGP
# MIGMMIGJMIGGBBRXFGhBDKha80JO+RZKUTYQ9NONmDBuMFqkWDBWMQswCQYDVQQG
# EwJQTDEhMB8GA1UEChMYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEuMSQwIgYDVQQD
# ExtDZXJ0dW0gVGltZXN0YW1waW5nIDIwMjEgQ0ECECjwd8EcNr3+X3QyR3AnLgMw
# DQYJKoZIhvcNAQEBBQAEggIAggH8JHAxbrc687ljyxbPzRTbTT0Uv4nfh6bfOufj
# Yx6Q0DS5Ewx9oFPdC6aeQ8aAStB0sFL3Mv1+LbzoEHzKB3EfDZDOK5rKbq/ZRAaq
# ixX7bKyQo4/d+DeaKhwlEmftxrzP2AGeuQn6KTQ1baE9htWypAs0EAwxVvBan37L
# E55Bo/Z4piaG3R/ZARXbKobNk4NlusACPmiqDqJgy9TSyGKcCCmxdK68D2Jkq408
# rDQm2qQ14bJeEy9UdhV/VYGcnKlvqkHEe0ncjm6z4pARPd8XYkX09x2ZiR7qWAuP
# Y3IE0CuwMF4/ml3mfe+1+v0uZX1YDcbOqh/7aRXNT8JdlQHIEhh1oa4kRjIbFr/0
# 6EoV7wGBzkP0CBuxXUZT+FMKCOih+2S4ndsUyoLyuAUx/UaTQr2e1H3nR5XGSQSw
# kgTiAyxmicllhwCwhfK3o3pRqReXRAVvRt6/SVjDopT6EHGObtBNW3tJv7CGz59o
# mOFHxRT0OJwQzPFegKcxS45OL0N4BXdNYRLxiZG0a/EcuQE1HlahwLtWF7qpp177
# 8luJfXb8zGV5L0/uJ8lQfmgKuefxgdMbI5WWZWgUacDoc53scJ4IcTZjxHQkK5Tz
# eDO3tJ36OJhdXVXj37Oz3DFkblw8tAJhHevS3yivbubjhfUFUBHiC2rSwn2plSdd
# JiY=
# SIG # End signature block
