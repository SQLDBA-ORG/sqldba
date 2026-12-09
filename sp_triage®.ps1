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
      - It never uploads anything and makes no network calls other than the SQL connections you ask for (and, only
        with the Entra ID sign-in, Microsoft's sign-in service for the sign-in itself).
      - It never creates logins, users or permissions. It runs with the login you give it and nothing more.
      - It never installs modules or other software on this computer.

    WHERE THE RESULTS GO
      Documents\SQLDBA-Runner\<date_time>\ : one CSV per result set, report.html and report.md (every
      result in one page, for a wiki), run.log, manifest.json (SHA-256 of every script and file), and a zip
      of the folder next to it. The CSVs at the top of the folder use the
      SQLTriage app's own file names and format, so they can be read by SQLTriage later.

    LOCKED-DOWN COMPUTERS
      If PowerShell runs in Constrained Language Mode, the runner shows the steps to run the .sql files
      (shipped beside it in the release zip) in SQL Server Management Studio instead.

.PARAMETER ServerList
    Instance names. Each value may hold several names separated by commas, semicolons or new lines.
    With -NoGui the run starts at once; without it, the names fill the box in the window.

.PARAMETER ServerListFile
    A text file with one instance name per line (blank lines and lines starting with # are skipped).

.PARAMETER NoGui
    Run in this console without a window (needs -ServerList or -ServerListFile).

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
    Runs sp_triage with @Anonymise = 1 (server, database, login, file and IP names become tokens) and names the
    instances Instance 1, 2, ... in report.html and report.md. The CSVs and run.log keep the real names, and the
    other scripts' results can still contain them. Off by default.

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
    could be reached; 5 cancelled; 6 a server setting could NOT be put back (check it by hand).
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
    [switch]   $AutoClose
)

$ErrorActionPreference = 'Stop'

$RunnerVersion = '2026.12.09'
$BundleSource = 'SQLTriage 553c2706 (2026-12-08)'
$BrandFaviconSvg = 'PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA2NCA2NCIgd2lkdGg9IjUxMiIgaGVpZ2h0PSI1MTIiIHJvbGU9ImltZyIgYXJpYS1sYWJlbD0iU1FMREJBIj4NCiAgPHRpdGxlPlNRTERCQTwvdGl0bGU+DQogIDwhLS0gZGF0YWJhc2UgY3lsaW5kZXIgKHN1cHBvcnRpbmcgZm9ybSwgbWlkLWdyZWVuKSAtLT4NCiAgPHBhdGggZD0iTTE5IDE5IFY0NSBBMTMgNC41IDAgMCAwIDQ1IDQ1IFYxOSIgZmlsbD0iIzM1RDA3QSIgZmlsbC1vcGFjaXR5PSIwLjEyIiBzdHJva2U9IiMyZjllNjgiIHN0cm9rZS13aWR0aD0iMy4yIiBzdHJva2UtbGluZWpvaW49InJvdW5kIi8+DQogIDxlbGxpcHNlIGN4PSIzMiIgY3k9IjE5IiByeD0iMTMiIHJ5PSI0LjUiIGZpbGw9IiMzNUQwN0EiIGZpbGwtb3BhY2l0eT0iMC4xMiIgc3Ryb2tlPSIjMmY5ZTY4IiBzdHJva2Utd2lkdGg9IjMuMiIvPg0KICA8IS0tIHZpdGFscyBwdWxzZSAodGhlIGhlcm86IFNRTCBoZWFsdGgvdHJpYWdlKSwgYnJpZ2h0IGdyZWVuIC0tPg0KICA8cGF0aCBkPSJNMTAgMzIgaDguNSBsMi42IC05LjUgbDQgMTguNSBsMyAtMTIuNSBsMi4yIDQgaDE5LjUiIGZpbGw9Im5vbmUiIHN0cm9rZT0iIzRCRTM5QSIgc3Ryb2tlLXdpZHRoPSI0LjIiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCIgc3Ryb2tlLWxpbmVqb2luPSJyb3VuZCIvPg0KPC9zdmc+DQo='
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
        Source = 'scripts/sp_ineachdb.sql 553c2706'
        ObjectText = 'creates procedure master.dbo.sp_ineachdb'
        RunText = ''
        AnonExec = ''
        Order = 0; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $false; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_ineachdb'; Kind = 'Procedure'; Note = '' })
        Writes = @()
        Batches = $null
        Data = @'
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
IQyvjC12GphfN/w9G4C4K1D4AAA==
'@
    },
    @{
        Id = 'sp_Blitz'
        Title = 'sp_Blitz (Brent Ozar''s health check)'
        SqlFileName = '02-sp_Blitz.sql'
        CsvName = 'sp_Blitz'
        Exec = 'EXEC [dbo].[sp_Blitz] @CheckUserDatabaseObjects = 1 , @CheckProcedureCache = 1 , @OutputType = ''TABLE'' , @OutputProcedureCache = 0 , @CheckProcedureCacheFilter = NULL, @CheckServerInfo = 1, @OutputDatabaseName = ''master'', @OutputSchemaName = ''dbo'', @OutputTableName = ''sqldba_sp_Blitz_output'', @BringThePain = 1;'
        Output = 'SELECT ID, ServerName, CONVERT(VARCHAR(30), CheckDate, 120) AS CheckDate, Priority, FindingsGroup, Finding, DatabaseName, URL, Details, QueryPlan, QueryPlanFiltered, CheckID FROM master.dbo.sqldba_sp_Blitz_output WHERE CheckDate = (SELECT MAX([CheckDate]) FROM master.dbo.sqldba_sp_Blitz_output) AND NOT (ISNULL(CheckID, 0) = 27 AND (ISNULL(Details, N'''') LIKE N''The sqldba[_]% table in the master database%'' OR ISNULL(Details, N'''') LIKE N''The stpSecurity[_]Checklist[_]Table table in the master database%''));'
        Note = ''
        Sha256 = '53c9d5e2468f6da3a0231672c50a050c302f224a6ad68a615e3e5ef3599d582e'
        Source = 'scripts/sp_Blitz.sql 553c2706'
        ObjectText = 'creates procedure master.dbo.sp_Blitz; writes table master.dbo.sqldba_sp_Blitz_output'
        RunText = 'EXEC [dbo].[sp_Blitz] @CheckUserDatabaseObjects = 1 , @CheckProcedureCache = 1 , @OutputType = ''TABLE'' , @OutputProcedureCache = 0 , @CheckProcedureCacheFilter = NULL, @CheckServerInfo = 1, @OutputDatabaseName = ''master'', @OutputSchemaName = ''dbo'', @OutputTableName = ''sqldba_sp_Blitz_output'', @BringThePain = 1; SELECT ID, ServerName, CONVERT(VARCHAR(30), CheckDate, 120) AS CheckDate, Priority, FindingsGroup, Finding, DatabaseName, URL, Details, QueryPlan, QueryPlanFiltered, CheckID FROM master.dbo.sqldba_sp_Blitz_output WHERE CheckDate = (SELECT MAX([CheckDate]) FROM master.dbo.sqldba_sp_Blitz_output) AND NOT (ISNULL(CheckID, 0) = 27 AND (ISNULL(Details, N'''') LIKE N''The sqldba[_]% table in the master database%'' OR ISNULL(Details, N'''') LIKE N''The stpSecurity[_]Checklist[_]Table table in the master database%''));'
        AnonExec = ''
        Order = 1; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = 'CheckDate'
        Requires = @('sp_ineachdb')
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_Blitz'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sqldba_sp_Blitz_output'; Kind = 'Table'; Note = '' })
        Batches = $null
        Data = @'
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
        Source = 'scripts/sp_PerfCheck.sql 553c2706'
        ObjectText = 'creates procedure master.dbo.sp_PerfCheck'
        RunText = 'EXEC dbo.sp_PerfCheck;'
        AnonExec = ''
        Order = 2; OutputIndex = 1; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $true; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''
        Requires = @()
        SkipOnEngineEdition = @()
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'sp_PerfCheck'; Kind = 'Procedure'; Note = '' })
        Writes = @()
        Batches = $null
        Data = @'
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
        Sha256 = '7a00d06f439f4519798e70ecb9538a525d1ad4484eaceb023f0d78ff8b09530f'
        Source = 'scripts/stpChecklist_Seguranca.sql 553c2706'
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
        Order = 3; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = '@ExportDBName = N''{db}'', @ExportSchema = N''{schema}'''; LatestColumn = 'evaldate'
        Requires = @()
        SkipOnEngineEdition = @(8)
        Objects = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'stpSecurity_Checklist'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dbo'; Name = 'stpSecurity_Checklist_Table'; Kind = 'Table'; Note = '' })
        Batches = $null
        Data = @'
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
        Sha256 = '022aee0643daf76d9418022a75a2e2b7f86e9eca5cdb9f65f94309dcad53f831'
        Source = 'scripts/SQLDBA.ORG.sp_triage.sql 553c2706'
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
        Order = 4; OutputIndex = 0; AnonIndex = 0; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $true; ExecIsScript = $false
        TargetParams = '@ExportDBName = N''{db}'', @ExportSchema = N''{schema}'''; LatestColumn = 'evaldate'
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
        Sha256 = '78fe57e7c1e6eaf2525bafc3fed30231bd87a7245dd132d428092cc5c17b8c09'
        Source = 'BPScripts/03. dba quick view.sql 553c2706'
        ObjectText = 'creates procedure msdb.dbo.SP_DBA_QUICKVIEW; writes schema master.dba, table master.dba.sqldba_quickview, view msdb.dbo.viewof_dba_quickview'
        RunText = 'EXEC msdb.dbo.SP_DBA_QUICKVIEW @SendEmail = 0;'
        AnonExec = ''
        Order = 5; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $false; Export = $true; EmptyIsNormal = $true; Install = $true; ExecIsScript = $false
        TargetParams = ''; LatestColumn = ''
        Requires = @()
        SkipOnEngineEdition = @(8)
        Objects = @(@{ Db = 'msdb'; Schema = 'dbo'; Name = 'SP_DBA_QUICKVIEW'; Kind = 'Procedure'; Note = '' })
        Writes = @(@{ Db = 'master'; Schema = 'dba'; Name = 'dba'; Kind = 'Schema'; Note = '' }, @{ Db = 'master'; Schema = 'dba'; Name = 'sqldba_quickview'; Kind = 'Table'; Note = 'the quick view deletes its own rows older than 60 days' }, @{ Db = 'msdb'; Schema = 'dbo'; Name = 'viewof_dba_quickview'; Kind = 'View'; Note = '' })
        Batches = $null
        Data = @'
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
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
        Sha256 = '0b5ae7d4d7994677bd8ae8cc38baa308752f259fb571946c9aeeb3d25fa6c189'
        Source = 'sqldba-runner/asbuilt-facts.sql sha256 9d683b02'
        ObjectText = 'creates nothing'
        RunText = 'the whole file 07-asbuilt-facts.sql'
        AnonExec = ''
        Order = 6; OutputIndex = 0; AnonIndex = -1; Timeout = 900
        Default = $true; Export = $true; EmptyIsNormal = $false; Install = $false; ExecIsScript = $true
        TargetParams = ''; LatestColumn = ''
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
    Write-Host ('Read-only instead (installs nothing): open ' + $CorpusSqlFileName + ' from the same folder, choose Query > Results To > Results to Text,')
    Write-Host '   and run it. Each check prints its id, title and severity, then one row: result, message, count, offenders.'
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
$Script:Target = @{ Db = 'master'; Schema = 'dbo'; Tag = ''; Active = $false; Names = @() }   # set by Set-RunnerTarget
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
    if ($null -ne $Script:Log) { $Script:Log.WriteLine($line); $Script:Log.Flush() }
    if ($null -ne $Script:JobLog) { $Script:JobLog.WriteLine($line); $Script:JobLog.Flush() }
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
    $res = @{ State = 'Older'; Server = @{ Version = ''; Date = '' }; Bundled = $bv; Text = '' }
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
            if ($null -eq $st) { $act = 'Create'; $text = 'missing: will be CREATED' }
            elseif ($Opt.UpdateExisting) { $act = 'Replace'; $text = 'exists' + $when + ': will be REPLACED with the bundled version' }
            elseif ($cmp.State -eq 'Older' -and $Opt.UpdateOutdated) { $act = 'Replace'; $text = 'exists' + $when + ', ' + $cmp.Text + ': will be REPLACED with the bundled version' }
            elseif ($anonNeedsCopy -and $cmp.State -ne 'Same') {
                # Anonymise names is trusted only with the bundled copy: an older copy may lack @Anonymise or hide less.
                $act = 'Skip'
                if ($cmp.State -eq 'Unreadable') { $text = 'exists' + $when + ', but this login cannot read its definition (VIEW DEFINITION), so the runner cannot confirm it is the bundled copy: with Anonymise names on, ' + $b.Id + ' will NOT run here' }
                else { $text = 'exists' + $when + ', ' + $cmp.Text + ': with Anonymise names on, ' + $b.Id + ' will NOT run here (update it, or use Pack to run the bundled copy beside it)' }
            }
            elseif ($cmp.State -eq 'Older') { $act = 'Outdated'; $text = 'exists' + $when + ', ' + $cmp.Text + ': AN UPDATE IS AVAILABLE. Left in place this run and the existing copy runs (update it with "Update procedures that differ", or use Pack to run the bundled copy beside it)' }
            else { $act = 'Keep'; $text = 'exists' + $when + ', ' + $cmp.Text + ': left in place, not changed' }
            if ($Opt.RemoveAfter -and $act -eq 'Create') { $text += '; removed after the run' }
            $rows.Add(@{ Script = $b.Id; Kind = $o.Kind; Object = (Get-ObjectDisplayName $o); Action = $act; Text = $text; Obj = $o; Existed = ($null -ne $st); Install = $true })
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
            if ($prep) { $v.Add('"' + $PrependServer + '"') }
            for ($i = 0; $i -lt $n; $i++) {
                $x = $r[$i]
                if ($null -eq $x -or $x -is [DBNull]) { $v.Add('""') } else { $v.Add('"' + $x.ToString().Replace('"', '""') + '"') }
            }
            $w.WriteLine(($v -join ','))
        }
    } finally { $w.Dispose() }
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
        $serverPart = Get-SafeFileName $Server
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
            $Result.Files.Add(@{ Server = $Server; Script = $Item.Id; File = $rel; Rows = $s.Table.Rows.Count; Columns = $s.Table.Columns.Count; Sha256 = (Get-RunnerFileSha256 $path) })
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
            $mp = Join-Path $mdir ((Get-SafeFileName $Server) + '_' + (Get-SafeFileName $Item.CsvName) + '.txt')
            [IO.File]::AppendAllText($mp, (($Script:InfoMessages -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($true)))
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
            [IO.File]::AppendAllText((Join-Path $mdir ((Get-SafeFileName $Server) + '_corpus_checks.txt')), (($Script:InfoMessages -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($true)))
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
    $path = Get-FreePath (Join-Path $RunDir ((Get-SafeFileName $Server) + '_corpus_checks_' + $stamp + '.csv'))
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
        Write-RunLog ("[$Server] Connected: " + $info.server_name + ', SQL Server ' + $info.version + ' ' + $info.edition + ' (engine edition ' + $ee + $(if ($DocEngineNames.ContainsKey($ee)) { ': ' + $DocEngineNames[$ee] } else { '' }) + ')')
        # Who the scripts run as, so a permission refusal can be told apart from a platform refusal (Managed Instance).
        Write-RunLog ("[$Server] Login " + $info.login_name + ': server roles ' + $info.server_roles + '; VIEW SERVER STATE ' + $(if ([string]$info.vss -eq '1') { 'yes' } else { 'no' }) + ', VIEW ANY DEFINITION ' + $(if ([string]$info.vad -eq '1') { 'yes' } else { 'no' }) + '; sysadmin=' + $sr.Sysadmin)
        if (-not $sr.Sysadmin) { Write-RunLog "[$Server] This login is not sysadmin: some scripts may fail or return less. The runner does not change permissions." 'WARN' }
        $plan = Get-ServerPlan $conn $Items $Opt $sr.EngineEdition
        $sr.Plan = @($plan | ForEach-Object { @{ Script = $_.Script; Kind = $_.Kind; Object = $_.Object; Action = $_.Action; Text = $_.Text } })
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
    # The heading for one instance. With "Anonymise names" the report says Instance 1, 2, ... (the CSVs and run.log
    # keep the real names; they stay on this computer).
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
        $abBase = $nn + '-' + $safe + '-asbuilt'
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
        $h.WriteLine('<p class="meta">Made by the sp_triage runner on this computer. Nothing was uploaded.</p></body></html>')
        $m.WriteLine('Made by the sp_triage runner on this computer. Nothing was uploaded.')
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
    $result = @{ Servers = (New-Object System.Collections.Generic.List[object]); Files = (New-Object System.Collections.Generic.List[object]); Errors = (New-Object System.Collections.Generic.List[object]); Cancelled = $false }
    if ($null -ne $Script:Docs) { $Script:Docs.Result = $result }
    $exit = 0
    try {
        $self = ''
        if ($PSCommandPath) { $self = Get-RunnerFileSha256 $PSCommandPath }
        Write-RunLog ('sp_triage runner ' + $RunnerVersion + ' (scripts from ' + $BundleSource + ')')
        Write-RunLog ('Runner file: ' + $PSCommandPath + ' SHA-256 ' + $self)
        Write-RunLog ('Computer: ' + $env:COMPUTERNAME + ', user: ' + $env:USERDOMAIN + '\' + $env:USERNAME + ', PowerShell ' + $PSVersionTable.PSVersion + ', ' + $ExecutionContext.SessionState.LanguageMode)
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
        Write-RunLog ('Servers (' + $Servers.Count + '): ' + ($Servers -join ', '))
        Write-RunLog ('Output folder: ' + $runDir)
        Write-RunLog 'Nothing is uploaded. Results stay in the output folder on this computer.'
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
        if ($result.Errors.Count -gt 0) { $exit = 1 }
        if (@($result.Servers | Where-Object { $_.Connected }).Count -eq 0) { $exit = 4 }
        if ($result.Cancelled) { $exit = 5 }
        if ($Script:SettingsNotPutBack.Count -gt 0) {
            $exit = 6
            Write-RunLog ('Server settings that could NOT be put back: ' + ($Script:SettingsNotPutBack -join '; ') + '. Check them by hand.') 'ERROR'
        }
    } catch {
        Write-RunLog ('Run stopped: ' + $_.Exception.Message) 'ERROR'
        $exit = 1
    } finally {
        $reports = @()
        if (-not $Opt.PlanOnly) {
            try {
                Write-RunReport $runDir $result $Opt $Items $stamp $exit
                $reports = @('report.html', 'report.md' | ForEach-Object { [ordered]@{ file = $_; sha256 = (Get-RunnerFileSha256 (Join-Path $runDir $_)) } })
                Write-RunLog 'Report: report.html and report.md (one section per instance and per result set).'
            } catch { Write-RunLog ('Could not write the report: ' + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere '' $_ }
            try {
                Write-DocIndex $runDir
                if ($null -ne $Script:Docs -and (Test-Path -LiteralPath $Script:Docs.Dir)) {
                    foreach ($df in (Get-ChildItem -LiteralPath $Script:Docs.Dir -File | Sort-Object Name)) { $reports += [ordered]@{ file = ('documentation\' + $df.Name); sha256 = (Get-RunnerFileSha256 $df.FullName) } }
                    Write-RunLog ('Documentation: documentation\index.html, and a health summary and an as-built per instance (.html and .md).')
                }
            } catch { Write-RunLog ('Could not write the documentation index: ' + $_.Exception.Message) 'ERROR'; Write-RunnerErrorWhere '' $_ }
        }
        $manifest = [ordered]@{
            runner = [ordered]@{ version = $RunnerVersion; file = [string]$PSCommandPath; sha256 = $self; scriptsFrom = $BundleSource }
            started = $stamp
            computer = $env:COMPUTERNAME
            options = [ordered]@{ readOnly = [bool]$Opt.ReadOnly; pack = [bool]$Opt.Pack; tag = [string]$Opt.Tag; targetDatabase = [string]$Script:Target.Db; targetSchema = [string]$Script:Target.Schema; updateOutdated = [bool]$Opt.UpdateOutdated; useLatest = [bool]$Opt.UseLatest; updateExisting = [bool]$Opt.UpdateExisting; removeAfter = [bool]$Opt.RemoveAfter; anonymise = [bool]$Opt.Anonymise; planOnly = [bool]$Opt.PlanOnly; encrypt = [bool]$Opt.Encrypt; trustServerCertificate = [bool]$Opt.TrustServerCertificate; windowsAuth = ($null -eq $Opt.Credential -and $Opt.Entra -ne 'Mfa'); entraMfa = ($Opt.Entra -eq 'Mfa') }
            scripts = @($Items | ForEach-Object { [ordered]@{ id = $_.Id; file = $_.SqlFileName; sha256 = $_.Sha256; source = $_.Source } })
            servers = @($result.Servers | ForEach-Object { [ordered]@{ server = $_.Server; connected = $_.Connected; version = $_.Version; sysadmin = $_.Sysadmin; engineEdition = $_.EngineEdition; ok = @($_.Ok); failed = @($_.Failed); notApplicable = @($_.NotApplicable); created = @($_.Created); removed = @($_.Removed); settingsPutBack = @($_.SettingsPutBack); plan = @($_.Plan | ForEach-Object { [ordered]@{ script = $_.Script; kind = $_.Kind; object = $_.Object; action = $_.Action; text = $_.Text } }) } })
            reports = $reports
            files = @($result.Files | ForEach-Object { [ordered]@{ file = $_.File; server = $_.Server; script = $_.Script; rows = $_.Rows; columns = $_.Columns; sha256 = $_.Sha256 } })
            errors = @($result.Errors | ForEach-Object { [ordered]@{ server = $_.Server; script = $_.Script; error = $_.Error } })
            cancelled = $result.Cancelled
            settingsNotPutBack = @($Script:SettingsNotPutBack | ForEach-Object { $_ })
            exitCode = $exit
        }
        $json = $manifest | ConvertTo-Json -Depth 8
        [IO.File]::WriteAllText((Join-Path $runDir 'manifest.json'), $json, (New-Object Text.UTF8Encoding($false)))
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
        Encrypt = (-not $NoEncrypt); TrustServerCertificate = (-not $NoTrustServerCertificate); QueryTimeout = $QueryTimeout
        ConnectTimeout = $ConnectTimeout; Scripts = $Scripts; OutputRoot = $OutputRoot
        Entra = $(if ($EntraMfa -and $null -eq $cred) { 'Mfa' } else { '' }); EntraTenant = $EntraTenant; EntraClientId = $EntraClientId
    }
}

function Test-RunnerOptions($Opt) {
    # '' when the options fit together, else the plain reason (a usage error: exit code 2, nothing connected).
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
        elseif ($servers.Count -eq 0) { Write-RunLog 'No server names given. Use -ServerList or -ServerListFile.' 'ERROR'; $code = 2 }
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
$head.Controls.Add((New-PlainLabel 'SQLDBA.ORG diagnostic scripts  |  results stay on this computer  |  nothing is uploaded' 20 38 700 20 '#5BE58C' 9))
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
$tb.Location = New-Object System.Drawing.Point(12, 66); $tb.Size = New-Object System.Drawing.Size(304, 168)
$tb.Anchor = 'Top,Left,Right,Bottom'
$tb.Font = New-Object System.Drawing.Font('Consolas', 10)
$left.Controls.Add($tb); $Ui.Servers = $tb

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
$cbAnon = New-OptionBox 'Anonymise names (sp_triage hides server, database and login names; the report says Instance 1, 2, ...)' 268 ([bool]$Anonymise)
$cbLatest = New-OptionBox 'Use latest results already on the server (a script whose results table has rows is not run again)' 289 ([bool]$UseLatest)
foreach ($c in @($cbUpd, $cbUpdOld, $cbPack, $cbRem, $cbAnon, $cbLatest)) { $right.Controls.Add($c) }
$Ui.Update = $cbUpd; $Ui.UpdOld = $cbUpdOld; $Ui.Pack = $cbPack; $Ui.Remove = $cbRem; $Ui.Anon = $cbAnon; $Ui.Latest = $cbLatest
$lblDb = New-PlainLabel 'Install into database' 28 317 140 20 '#4E5D56' 9
$tbDb = New-Object System.Windows.Forms.TextBox; $tbDb.Location = New-Object System.Drawing.Point(168, 314); $tbDb.Size = New-Object System.Drawing.Size(150, 24); $tbDb.Text = $TargetDatabase
$lblSc = New-PlainLabel 'schema' 330 317 52 20 '#4E5D56' 9
$tbSc = New-Object System.Windows.Forms.TextBox; $tbSc.Location = New-Object System.Drawing.Point(384, 314); $tbSc.Size = New-Object System.Drawing.Size(110, 24); $tbSc.Text = $TargetSchema
$lblTgt = New-PlainLabel '(must exist; default master / dbo)' 502 317 200 20 '#4E5D56' 8.75
foreach ($c in @($lblDb, $tbDb, $lblSc, $tbSc, $lblTgt)) { $right.Controls.Add($c) }
$Ui.TargetDb = $tbDb; $Ui.TargetSchema = $tbSc
$right.Controls.Add((New-PlainLabel 'What will happen (press Check servers first: Run is enabled after a check that passes)' 12 344 684 20 '#0D1211' 10 $true))
$lv = New-Object System.Windows.Forms.ListView
$lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $false; $lv.HeaderStyle = 'Nonclickable'; $lv.BorderStyle = 'FixedSingle'
$lv.Location = New-Object System.Drawing.Point(12, 366); $lv.Size = New-Object System.Drawing.Size(684, 92); $lv.Anchor = 'Top,Left,Right,Bottom'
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
}
$tb.Add_TextChanged($invalidate); $tbDb.Add_TextChanged($invalidate); $tbSc.Add_TextChanged($invalidate); $tbDb.Add_TextChanged($setScriptTexts); $tbSc.Add_TextChanged($setScriptTexts); & $setScriptTexts; $tbUser.Add_TextChanged($invalidate)
$clb.Add_ItemCheck($invalidate)
foreach ($c in @($rbInst, $rbRo, $cbUpd, $cbUpdOld, $cbPack, $cbRem, $cbAnon, $cbLatest, $rbWin, $rbSql, $rbEntra, $cbEnc, $cbTrust)) { $c.Add_CheckedChanged($invalidate) }
foreach ($c in @($rbInst, $rbRo, $cbPack)) { $c.Add_CheckedChanged($setMode) }
& $setMode
$Script:UiLoading = $false

function Add-UiLog([string] $Text) {
    if ($Text -eq '') { return }
    $Ui.Log.AppendText($Text.Replace("`r`n", "`n").Replace("`n", "`r`n"))
}

function Set-UiBusy([bool] $Busy) {
    foreach ($c in @($Ui.Check, $Ui.Servers, $Ui.Scripts, $Ui.Update, $Ui.UpdOld, $Ui.Pack, $Ui.Remove, $Ui.Anon, $Ui.Latest, $Ui.TargetDb, $Ui.TargetSchema, $Ui.ModeInstall, $Ui.ModeRead, $Ui.SqlAuth, $Ui.EntraAuth, $Ui.Encrypt, $Ui.Trust)) { $c.Enabled = -not $Busy }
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
    $Script:Job = @{ Proc = $p; Dir = $dir; Kind = $Kind; Offset = 0; ThenRun = $false; Stopping = $false; Cancelled = $false; RunDir = ''; WasStopped = $false }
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
    $counts = @{ Create = 0; Replace = 0; Keep = 0; NoConnect = 0; Failed = 0; Skip = 0; Outdated = 0; Reuse = 0; Query = 0; OutdatedList = (New-Object System.Collections.Generic.List[string]); Read = ($null -ne $m); Servers = 0 }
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
                elseif ($r.action -eq 'Outdated') { $it.ForeColor = Get-ThemeColor '#7A4E00'; $counts.Outdated++; $counts.OutdatedList.Add(($s.server + ': ' + [string]$r.object)) }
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
            $msg += "`r`n`r`n" + 'Run now?'
            if ([System.Windows.Forms.MessageBox]::Show($Ui.Form, $msg, 'sp_triage runner', 'YesNo', 'Question') -eq 'Yes') { Start-UiJob 'run' }
        }
        return
    }
    if ($j.Kind -eq 'run') {
        $Script:LastRunDir = $runDir
        $Ui.Open.Enabled = ($runDir -ne '' -and (Test-Path -LiteralPath $runDir))
        $Ui.Fill.Width = $Ui.Track.Width
        $txt = 'Finished.'
        if ($code -eq 0) { $txt = 'Finished: every script ran. Results: ' + $runDir + '.zip' }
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

if ($ScreenshotPath -ne '' -or $AutoClose -or $AutoPlan) {
    # Test hooks: start the plan, then save the window and close.
    $Script:TestTimer = New-Object System.Windows.Forms.Timer
    $Script:TestTimer.Interval = 500
    $Script:TestStage = 0
    $Script:TestTimer.Add_Tick({
        if ($Script:TestStage -eq 0) { $Script:TestStage = 1; if ($AutoPlan) { Start-UiJob 'plan' }; return }
        if ($null -ne $Script:Job) { return }
        $Script:TestTimer.Stop()
        if ($ScreenshotPath -ne '') { Save-UiShot $ScreenshotPath }
        if ($AutoClose) { $form.Close() }
    })
    $form.Add_Shown({ $Script:TestTimer.Start() })
}

Add-UiLog ('sp_triage runner ' + $RunnerVersion + '. Scripts from ' + $BundleSource + '. Nothing is uploaded; results go to Documents\SQLDBA-Runner.' + "`r`n")
[void]$form.ShowDialog()
exit 0

# SIG # Begin signature block
# MIIoTgYJKoZIhvcNAQcCoIIoPzCCKDsCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCBYFK9fd8FtddOV
# EkfIRJsD+JKcCRimQj7e4WkSSvIw0qCCDPgwggY3MIIEH6ADAgECAhBNCqGd6cYB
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
# gjcCARUwLwYJKoZIhvcNAQkEMSIEIPEuo4MiAQ9WM2ipPqd459R/Gg6SUiPUcgeC
# 3t5E4kb6MA0GCSqGSIb3DQEBAQUABIIBgMgZ1xZIjAEa2N0hLzSvf9NG08VwJN/b
# QzJ8GRrCDnOO41o3pZ0ofY0HaP+r5GNHSukqcwsi9OaeQsrVvTrN8XVnAsMgKYxS
# eP7upbsDetukwMkLLe5lZr3jGmHUKlaa2vaO8WZWlcTsLPZLt92bRKuO0yWe/RVl
# E+V+r4SaX+1zSYin52+pRXsln8eWnc2TB9g99R76SR9itb6Uv0ACfKLsXGD3937P
# +O1EXBLChN+WOCYP4FlGrfvhDVuYQ4IhFfFJA2oIRvGgaxJ6xpfXiU0GMZA9ULp+
# ThJ3zloLQOC6rEWjbpaw7L8O0mfBlnQNNx1amFcOE9Sn0TmtRCW1f6m8NzIYiLjX
# bTvVDDLf6cWbl98QlL4E3qxSHgV42eJooiDMoUO2mrMveo3u8PRVxEQ7gnN3iCQa
# uxL6rWqnBmlUg8Vfk3apFV6Zcx9H/DYKv6rX1/30yubpaxHzhIcoPHQ97+m/+F9u
# EOt8/YgHXjRxmPajF6DZrFNt9q+GYKNZhKGCGBUwghgRBgorBgEEAYI3AwMBMYIY
# ATCCF/0GCSqGSIb3DQEHAqCCF+4wghfqAgEDMQ0wCwYJYIZIAWUDBAICMIHOBgsq
# hkiG9w0BCRABBKCBvgSBuzCBuAIBAQYLKoRoAYb2dwIFAQswMTANBglghkgBZQME
# AgEFAAQglAWwXd3g02dvWMfxZeJ2+RpjxGwMWLD0/sy+C/HdKmECBwqofHjGhGUY
# DzIwMjYxMjA5MDQxMzAxWjADAgEBoFSkUjBQMQswCQYDVQQGEwJQTDEhMB8GA1UE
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
# hvcNAQkDMQ0GCyqGSIb3DQEJEAEEMBwGCSqGSIb3DQEJBTEPFw0yNjEyMDkwNDEz
# MDFaMDcGCyqGSIb3DQEJEAIvMSgwJjAkMCIEIIW+kOEK0kONfMkotq9IsJqyCBd8
# 7PiwEmxY05EFJcQ8MD8GCSqGSIb3DQEJBDEyBDCn+xFwYjjY6VH48UkZmhJu71GG
# 0Owuk06p7XUS2CGYAKhiTdgUz83L7/q8MFkOMBowgZ8GCyqGSIb3DQEJEAIMMYGP
# MIGMMIGJMIGGBBRXFGhBDKha80JO+RZKUTYQ9NONmDBuMFqkWDBWMQswCQYDVQQG
# EwJQTDEhMB8GA1UEChMYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEuMSQwIgYDVQQD
# ExtDZXJ0dW0gVGltZXN0YW1waW5nIDIwMjEgQ0ECECjwd8EcNr3+X3QyR3AnLgMw
# DQYJKoZIhvcNAQEBBQAEggIADr+Ke8r08+wopVOcUdQdSsGQgW1vJmhdVSOi4qhB
# GT8Dcow8vOG3kWEsgbjF+PjVK5bYvSe5/vDe3/dgfK69V/wNpd4gnRtlAbqU+OYA
# BnR1tQMnFCKpjJM0x40vPr+2FjFeyJzVCWFDuIE3/qGWz7Bwah4wWip53TGWoMMX
# vbNvcgs23n++EvKxI8mxmvpdIC83XhJTNCFMZdIMQ9HoBMoV6JA68YVEm+9bJfmO
# Fwa0wDGlb3uKPSh6QDlgbWTGjkg9T1hd/ut02/abZ7FuHSBBPBBoordFonNX1D3a
# VT/8K5KMr9+KbvjTOYcKLtananeyZrnBiklDs4HgOARXgXzNt9gNDa6CchgxC6xJ
# pjlwg7S92+Y910VOAahVKk39bbc4Zr/j091u3dU2PvzhQXkX4tncIxX/8We9NBo/
# pZ+n3gp7KcZ3TQC3+YKmq3GcZqlRliLZHLzELOFf//mm4Y/2cky4vGb8p6mKqbxj
# SxzrlW0h/5D+KRfAptD5mneNtIPj/9325EmoMt9aqrRDBi55gblcA1UpNfW71ESU
# eMlrd5wEAMPxd+0efP+7WXzHeF9Oub6uOPDwEQxLEkl8aOuNfCwEegIOliUKFPqc
# 7BS8IvAgr+SP09aIcVDRdeBXvKqQWzeiXdhKbkTNhtkvgJBm5LIGDtdMidqxyuoP
# dIY=
# SIG # End signature block
