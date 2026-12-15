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
    [switch]   $AutoClose
)

$ErrorActionPreference = 'Stop'

$RunnerVersion = '2026.12.16'
$BundleSource = 'SQLTriage ffedb320 (2026-12-15)'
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
        Source = 'scripts/sp_ineachdb.sql ffedb320'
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
        Source = 'scripts/sp_Blitz.sql ffedb320'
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
        Source = 'scripts/sp_PerfCheck.sql ffedb320'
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
        Source = 'scripts/stpChecklist_Seguranca.sql ffedb320'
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
        Sha256 = '73068cddc6e3e976cd1efb9ac2b3e7c54bae50926f1faed9aa08c2a06dfbc8cd'
        Source = 'scripts/SQLDBA.ORG.sp_triage.sql ffedb320'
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
3BKHHmRaXUW3zsdQfpTYyTKWbhsSt27mUeJCdxZG7lr2uKot6/aw1AC3En24atWihj8OffuigZ6DME6aKyDLmDqNOMXCtLGIGzYe7u53SV1Ua3bUcijIMGv7
dwNI1ZZ7S+/nnwwi9SK3+e/KIBZZLu+ITFXBe86w8SZxS+3NOs71WPUf6ZBeAF7TKHc6VoqqXfkY7I5EEmt420ncYorBJ+1O3nJ3l/LgrJRIeQXMd74e7Prd
mO7cppAZRwDb2ioAg+jFo78fHff0S2EQiN1/wu0KNu9jO8D4yJ6EUKVXMWdgi13ITbLw7WQWRnPhuDN76ScxJG0CPyc7/z1vH0dstje/b3Y2m+2f6tsl+KuQ
pivL+x/bV6D6iNzUPc+LMZlbKi/IWASZcM6Bw5My/KmbW266GAZcLdRdOPQvkAf/4QF58PxlbLDhb48Ge7tHTaTXzcOj3bejZrd/B2b8hy8v/HHo2k4sCq9T
lUGQtFA0XRpGBe9M/+bPwSPn984Tm/xQbPKPYnzQFZBFzpthektx5d6g5/Jy0UJzl/Yuho66Mbn4ownOZr2GzMSZqsS6h71+b9wb9JWLMyUqdINpdIPGsia0
hBkVyYkKvyVnMYH5hraE66ECVuU7VBkQgZo2itiW6sEFubs9dfTCLHr6A+gAM3bAzGnXYjVfstTen0CiUnD0mVA64vK7dAtXRl19iyhM3CkomdBaCnNH387x
uxjUWOqNJyv+2b0Rv8Clqxla9cWmPEeLyLuWS38TLnH5xXJRFQkfHa18/5yyYlKmhClbW+xp64wCQ84954PY0UC8+1Z2e1kEdmFPyfMNZmxxncBynAN01Tlt
S0wMYtXvNvPI6WpuejI/pxO6MdsYAYeMTCXGHFlWbEwQKDigI6BbXBSzyfrmwvyMWcaRrEit7PgN5k9L3rgjCVx1J0h1/MjBcruy3+Gbq2Kj9zx1v0uPMJ6U
bdOsUHm0sE+mbrHf3orm4DP3Cpz33KsWvwuj8+RyOZ8sIg+P8tRtpb8NL76p2yrbUjoO8qpir7LZ7V+0jZw00lFotdX+SrPaQ0LvjBH/io27OGKtlG6L1837
Jau5SvSauvm4JflMWX36lqU0czuWVXbHyQWn281qENScfmxoBnesAq4prQowh1dMfQrTnMVptrjHf5z99ljbjVp7OxycnmiLunIayzxEVzgK3ALW/ns5hWZ4
ly2Nu4BNF39+11DiDDqlfqH8XppiOZnxKFXq6Gj0VLaKmieFSzEHnFfyiBqan0pYrLr0juR6dDRJuOjmdoLpsJIQw9u0ub6DA6nudQTXIbtEGz7OktYZXkl3
n5tbbcjQRknaVTUFlIZFs9rFLjIJBufkBUxnZIYYYdAaqJC5emSUveShJizHG7TX3kfVBsihK6bFW2Pv49Ac+ty+gc1359GbJ2YNN2pjDo0wl1WVodol55Zb
cB7QT/Y29pnmyebrjkavoFdftBl7NQvUW9gxtOkafhdV9Xz5zsMeB6yz27rPoJIrey9+ZWEPNRJUtJExebPI50X83sy9hy6TDqniyMUmRq68ZT2hw6Lm7ccH
1LyVy/eGBm580G3ud4fj5t7u/s+nJxVt4J2fvtRcv/kzIrP+FhNBPhl5ltYAV+YzUohw/WdQ1ZVvtieV3UOp7H4SezijTY33K1PgkZK5TN1A93l6lyNcMTpa
pxu/RWo7UKmQe9PEBQwnM+LxpahlgixhFrUwVjsQ4CQrpnZi++FFQSI54FW34LhAdc+oUTvQvVCxggjsOm7MXv6aNpD69TD6P1b30Q9nQmyW5DDyAaWbdPy+
cA0ZbSpdoCiKbX2pYltvy4xYpBhDMVLbjVnnAtnbhXGGq8UBW5aK/EVaY2U2t2XV6ykN6NBJbePZtNi83rfeLDJ6mAVrXGgXaBqXasq0VBl20BuNe/39sakr
WE9DNsfQ00nYYubKxQS3E8RQgH++YLVYVg/2u2i8Ut5Acq9eIC7BfSO6IQ3Wv58W7AH31JPq6xFUX8x8GtovDMz5olReDxocbWxzzFbLTAPPFZ/gdRyhCtQK
r1erFVAyLUi6VFWG1wbDwjtq4fgUKsIkM+8UyCVVpPcr9wZEdxB7ygX1cu0U3opSO/XIqa51ttXQxT2IMuo25QyqDIq63ze1aNl1U5ohqSiqvHBPuhHSjfz0
gLqRPM9bQVNCCpJmt78/fH8C++/uepPN9heIYkp6E+N0peoRpCYp32RnlCNIhiX9pew1pXTrSZ9y9w36pF15IO1Kpy2O3TnsUmc5X8RFm7ElLcaktD6fY/lz
Lh+T1S0k7A4SmRX218OoJ8yAgBJ9xB1dY4ipjEhdpE9AGOQ0AGo4OMqWOArDK4z0gZjn5XxhomC6uBtA6TOjXFleECfAdK2PjfXGKfNRKVqS3ZGYOzL422lN
I9dG437izV3xukDCGL0fnY73ZWbu6rKrk5FdnTLZ9feSGfSFfSxp4Y+HnWRs74eRBdYyMWr9QFu79EcvIjnVmFKconvIHFqPQObAWOVVvUL1Mj6udvIRvpMs
g2JqL2P37kztl8ewdtoPyLAad5POlB53jwfD982D0+OTUfPd7i/d5mB//3Q47B40YW1Oj0+ah72j7qh5MuyOuv1xRfveD50vlU81TnmJKKzGG7mLEPw0i0rf
uHaUYzaJTfy9uEJ9Fzxxfg/F+XXEkReAWy8xEczn8Q9h+x8hF+9l6DtkfUJ0Ry5rxQKAa6LwIyWOC4Q7XyQ3RgUQhBSnfvDSEubFhnIiNYyRxzYhGBNCrB25
6zCQcXSNDvtFLBN3LvOF75d+4OMUnWMPjSjVB3dXfnig/ui6AKg/fVhKbJRa30Dul+sKYKzRNTNvhlOpMVdQzg/Qj9QPrvhrBhKNrtPfWgKA6BpRRGlTskuU
0nbLjpdICxJ79/S4ZpjPlPhbx4nOC8FQ3+kJML/qMSyxFJqBzSBV3NxeLLzgIkZ6za81LH/FGBEyjaY05P2onNqkntjwaas/QIxsSq3KW6fLpxTzRV9oyGmB
PiB4OGzGUYJDiggHeHKZHGTogW/QlZxvYHrmqyDClOLBrMCnMb31Mt0pVJGKmpeQW+BKl8riiWXCTg3ALKCLZeBUrosIkFaVseW4xvrtADd6/EpOc38rE70W
D21MrtlvmIUZpINgIA5WmkGgqvkVbKTE8320wIM2DXlmvAh4hVPF/xz4gsi7uMRgQRs57xv80BCw7yaarBgEiio4ClAN4Nb1OGKpZW0/BB//+yV16HQeMiu7
ecp0Zv2o1/8ZGHN0xG7uD/qHvbenw6qxri+/WJ+7Fdsq5oQqUfgRZPT89UnOpq4fBheI+WWbtf1JMp8be+qJ9b8n60+0an8ZJ+Ec+z+GbuwIbc5jUZuG0WIZ
i4VNlGNix94UIA7qlmR3DtzJ8oI5NC0IcMxvxt7cPR691W8ReXQaypuhAU4d4pklFpF77YVLuAJcyHgSXm2Z96b8tgZeIPDxQe/wsHbcOzrqjbr7g/5BI202
rV/gnFti7vm+RyDQsZXvp9hJHSykig5QOfUCHVE67fp4sxO/Ub5amSXIfYkaoq+/ev7t7sGB6Hd/BRRrwtslLB5mobzABfHodym28fzbZsX/vv5qo9kcd49P
jnbHXfxR7b+s6Fe2e0HZid54FlZe6drEkhtn6vb8QA8aQj7SHtAVkT5gqssP6oL+lR6QkEdS61LDosGkf1Dxx+5ltpOynAWwitjVLesZ1yrfpZdjUZV4gawe
ABUk8U4bBZypF5svNl9+99OLzZdovnnEC6YbOM1w1mRyBxC2YNwRtUACa0ZL4DfdyK0/4o3zh7xyVhKx8ivH/Ia6DYgJqEfiY9FudPIEs+SED7snR7v73Vr2
VcM6sxpcf1OcoTvgujQ3C2D1dMfdfseJ3P44AJ8FtdRu4UkrXnvabY9zqTzsTQgFq/e62dx1HHEE7iSJIEGHKCi8ussQxK6JsUqdSjB0oFagCiGNBMnZaPub
oa+WFBQC4SVbuGp4CtAOxnEHQHBBUMkpY8suZBghDs3Cjkpsq057C7QWtu9LB5oIui7lPS9IKLA0JlA+GsvXXwkh/sq3iyx7TlMmajFEBXCUQZ2cEXz7xnWk
oslOqJZtgrb+CBSVIc0hF2VsYBvK5B5vsI0h1DQKl9HUFabs9yPQcBx7rqBOxPW4BgJKb7VKBmLV0WF0MCY3Yab3ZYUliBp7PIMTc2lJFBt6h1pnKnxWVw7L
oMu8+zhQOfn8294MFDa0uLgKDbha6YHaSQXk1iQpI7juQU+SaZIVX3FDenCiqZU3BjZXTGiaTXRrOHMm4YfWmaztg3iD+obT2I0kQv8Ao1RipI4Nfn8ShVPX
WUbuPsTlyFcDbHV8s3CRHwUgLyt9nvumraojN5NeMAs5gpm+0HMEQI0KhZ/fj6aX7tyWb51JmL4aw8jlm+zyNMSbvcgLLsaX7ontyTS5SHrX2yNyxw6G62/3
qhvhEJVwpbsAPZAid+oGiXwoPjKxc69tf2lDQo3CLVGVF89w4hk+PMOFmwxzXRLan376qSEs6jsSKWA0i6WEqminogYXsRPObQ9Y98bo70cSVAl+wuAhFgBf
yf5rP/BPxekrVaEAXgGPSs1KWVZhWdazN6CHPsD2nlmWJc7o7w9UKexo2IBYWZ47wn1/AHEdwB1BIanoazZPIi8ErQOk92i323haG+LQCxxQmb2NwuWigdVa
amtvYWwJF6H+a4fH7INGxZEXb2haUZRmUDmYI+rAYn39FYsxqvtiRylC5/an2pl68QElwgoVbrzb/aXXf2t4ZDU3U/auLl7lq4a+Kt1c70DsjvZheerAh+BB
fjQ5KnsEn4Sl9YSlMi5Kk5usZ7kS9xB1/ihy1j0Y55E7XSKhwKNBnm5rcdHQi6p6JtXoVDUqt37m/jR5s2QhvzxX3T3He/pR+KWi5tdlnoqYhTsOVt36mBt0
f3B0ftTtvx2/q14PkIh34Uewihx6n/Q5fBAq11+10LjNq/YUQRRAojkJo2R5sXRjKawg4n8sasWLAyZHWHk8+298O7hYklHCshYJUseY8IkUnwOeizKqvCWG
S5Dmij53A8tqYS6rP+AS3osfXL3LvxDmsNNudxrCWjmmL4ZplByjzh2eac3gA3EmW6L309BxPzxj5g/5vHQSiNU727cT9yKMbj4AH2Vtw8OzsZf4XCGzFWdk
UP/QsCwL7bKyKG47DAGwA1h+OxC9OF66qrpnZ2N3ehl44O7mflr4dmDLVWyIs3TXfhCSbaxIDRQPmY45y0SqF/U1Kq/KTmqNGNwkTX6eo1zBMZDCzw/DK7hx
7KSYU3k0lnQl4X5iTp+Y07swp7Tx76aS3thoNmPXd6cpP4rPqrOkT7aHdW0P++AOB2RouajAySoTu+gF13bkQcaETVKAD/pdSOIwBfg4Cr50KXWTmLjTcI5w
b7IFVIvvohsPHoYgxPAxCgWpaQRMtCGmkzyB3dZFS9io2XZc35u4EegToIU6h6RpCUijZbAlXsHivW6IV0wDXlvb2Dm4orApTlmpygXYqPEFtncC43JSO4Yr
Zt6n5nIh2Ac2DrEYxrjsD7vdPloNUKMpFnZyGYtJmFyKqR1FNxhZvsv2AntGYbEA3R0CVEaKczQlaxDN2DZwpthbbAi4WLWKpIavwHB9/RVwXAZfIjTGROic
ifSB+/qrOmjtgVx//dUGsRfgbaTNs4UPkf73syugeYTFLbqe8EJB2tygE5X1v41bxg3G/r98BzCtLnUvMz5Om6H0eWYDTLyN2wmHIr0KcZT9MBkug6+/ymaM
lZdu/PVXqe94a+T+BpzANhwS3hu3LAkcfMlaQCRgykI2hMb2wSvQH5KiEF4SEyqfHzBLmpqO2j802z9uSXgG8WlxPp078aXr+2KvezgATKngRmYzBSCXOIlc
e45ucxh65XvA9zeFLWLYDGRTmntOkwrK0xq7biB879rdEsfxBZCgI/fa9UUHUlRMMGAGqpsARqxK5wYzp9k6I5hhIWRnG8J37WsgSnqv3QDoktMS70IP0cd2
9wa/dOlkFZ48JjZ4ALH6Gobq6HVOwyBezjHcFOtYROEUDGIzOxKuHfmeG1FmGa2nakrJKgh+D1h7GIhL1/aTyxs+89CTyG1yLjuOz7BFEDbDBR/aQ/HmH4v9
uTOC3vxqx4PZjG4wXbMiA0qnYTDzLsAL0dLGAGQfvQe6ykVUsSAFdav0BLvONWwsZ0A5yfXGM1BcZtPg4C5s/lhwRnPZiWwvqBtlTckcWBnnB310tGOKmkwR
QmnDepGgJOm6tTlaBq3Cm6yEudZ7Ac7Hvf7bLS36s+gwJaEYHB6Kplj4LgDAOl6MooWXQNKFJSVgKeuCptNjg2+7ufmild6uW6vFUQo0Ah+cMEii0IeER5E9
TYBECAF8LjqPAMcAdm213em+lLbrN91PENkmduQZImaM4FpdfNckEznfMjXKeAev7cVC4riK5cIPbYdPsu3U1Yv0JrRiEU8jIBnu9DJsKdOcHXiJF7vABaAj
0aC/322gwN7Qr13Z00lkB4Dw18LGRtLR4MVPAGTtAh8SnF/ageO7YnKTuHFD/IYpFBNkX6FbnfaPojbsvj3f6/V3h+9F5F54cRLdCNBruHGdL+s+iRfNFx0M
JIDMDpIUxst4Qbk2ODVxuoDC2mWiyVQynE6XUeQ6FmXt8V07cp0tMrWD3gpiwaBgE4K97Gh66YHfPrFA4Qw0HEhosV2rlxDrk1xG4fLikmMDQsw86Foy4CFO
IBItDkVkf6RJYKhF4i2QD3IAbKAH+xo5t5iH227+2BDg5t7ZbIjOSxg88Wm2iBf21G0AuQQRlq64hlgGELi7PzgitxIhQOPsBZ3zt27gRrYPk7wpanDhEJLv
NPR91A8IuEsS1XAdvAu8iyCMcLvBZLEEo9FOGOHuXkMcHWKB/SHGyvjuLCEujO8v3uuxhVE2XE3cEn3CruQHFJszHu72R0eYTQZ9KaaRt0iYwGPgAiSEZJCD
zXb7x4zrQ34TK8n0ePcf4PW+n0R+99MiKnyxf2lj5nvpIKEKQ6DFf03/n5zZolm19I+wIqKrv77rHXW1p6/Ei01TR6hegQoRYgF+aggIQ+68qKcCpd4TKUui
eU69IRaL1q9QNt/Uh0ksGakEhGXV02AQrf/p389SUzsWyk80dIw5rZWUEj5XLBP0M5WMeSQNmmzUeVBJlIppfCYrduv3WnG9EqJTlSqgovrHxJ1X+piKGi0T
O1+taSqrfS71lBW+5qLM4iMmRjE3o8Nj5Ja1/Ib+UsMOaIgi5jGKme35cAWA3N5udBpVw5Cff6t1IJW8p5fhlUsyZEtQbnONtcfrnnzCVp2RrDRKSblsBGCn
Bh20sCApZlYBftegDXAaA14jXMh0EYT16vqxK1mCFJQXhYuWqNl1Sm584ttYL1+N3LIEfoKM0ylrI2wfBoQJrGxkDgNpIJKqhv9APgCbxZvtEqElYoYlhuui
sOa43hK1SV0MAmBmFm7UnAJLF1/aDkUc4dVJLYLyovZXmJnzZUMAKa6LuR1dcfS2EGytwjse73+OBhW1d14CDU3r4sSOY1DZQMASWGgRr3fmRXGyJS49/s18
wCBy8OKFW9R3E5gI6F1DDZr3Ao26cOKISn/3w4uXL8UzqJCWyiamh/mDC4pcxfmPL8MIPqR+4GtK9oHxfJ4Dyp4kvHKDbdbM7A1O+wfdA/qgthc47F+4IA0K
WpQoHbiNWpy5lxCLg5v6QAIyus6FK9kq6hsQUwfvYFoDaDuEdOEk2eG8mJermIaLG0Zrh/oopJam4PsXP7zcrG9BTC5AJKiOgOgHsw9YJH74kfKoITSZHV1p
376oN0gc5swn7id7mvg3Mk8KL48XC+a4GB8FRcmAKntGc/RMa10upLZl9fcNtbPST0AnRMIlBRND1dyK7DatJc3ARVjfRtvNiQXsoHdxOQmXHN3L8Da2mC19
X8RJuACODYtmGoXjzkj3qixuTZTFQZkGB+mYmHY7EN832u222s8x0j446mHsOsTB1xw+C5sc4adPgZwWGCNutpZQSiwIyuBQ60juUDqfMGj6LcFpZCRqtAwa
msruRrGPwvbDwJX00/20iKRPLZzhufcJU3vM7YUkN8gUS60p3BJhhIcp8pB9BRHCI8UnmMS8Ke9Wyc7VbI0RBhHbh4hLzmE4X3i+FB9Qhhq+l9rBKey6eksc
avO4hXSBigOshMcEgXtnBySXgWIFcE8Dl+LO0+uSLqRtWFT+BucR5INYHO2OxiRez0EphKl76cSGgatyN0rRju9oCoWHxSH9yKzgKpEEIUirw4u7xqOG39Qz
qKi+xaKGdIi2YuGE4RyUAJEdxDbxV8ofm3cuo19AL1mAhSpFDfRVL356AeYrOQK1dsT7k3zdlucaaL4X88Rg1YYYACMYRNA/Enhrg4jQvnoH3f64N35f64Aa
4GTYOwaR8+fue+DMfsMi0o4P9jGjwgNZWXBbVVNx1pe60LqqsCEOw6i3EHu9FY30BOI+4N997e+/aX8f6C/QVzbvGkgvT1e+PbnU+8kPx3CuM5/Id3uBA73n
Xz+Dz42h91UF9wsqPrGTktLHuV7CrUFOHiYbaTKwvcMS/H5NO4xsARAKgJWTqHItGqQGaw3t9voH3X/U+tZ/JcBAcyHMblXPGWvSXs3tBYQF4BXCpBhJo9UQ
ne8bolPXEDpulYtSDowwMrjD6WPNz0TJa3JyQQD75gx4a427IBa6mT6lSxOffvgGhb79YRc6R5ub+KiFqPUOcJdr+1qHedGK1VNZIGz1DsStad1ltDaNjU0B
YUtDAoCkyq9ec5gfOunUTnbHtD5yuBALzmLkCqEclw8WuPB7XZa8rRK0hJZWxPLk+j1hmfJevZDC4W2V4EKSWqLk/NDq1nUFNG/hEPYp9kLJ8KnMd69FQglx
ND49PKzJjxpr14jmVzJwoWCoPpJp47OKhFsGcZedYo5E+7Jxv7rzY9K/1AamlBu3DarqrjUHJNE21q6zYCD8lTYIpWS5bRAVT05mEBInZO06CwbBX6WDSLU1
twyi6sk1B8FfNdavMz8I+RUPojIx18G05OWwOxILANBawLWwg7cDmqKYC1ykDWgfZOu6rW1oIKQGoJ0UjwvuyaJrQ104ksaA1Xldyp3eXvoxr1TjClKevRMf
qo9y0z9Y/9QOrFRjPQ2UZTaC+eralHljjZf41JoCeM9M+hHWNOgfXXWACVIaogP/zoRCkREK5EcAJ1bwAuuA3C2lLzsv4C1efiUF2iWfW/+rpFHredmLLau0
LWu77KNG2Yta2Yv6imZ2yj56U/birOzFhxXNWFbZV38pe/Gq7MXrFe3837KP/qvsxf8re3Fe9uK/l71olr34H2Uv/lr24r+VvfiPshfflr14Vvbim7IX/yp7
8b/LXvyfshct8E0Az1wJxqpMCCzUZgEs6XmJiLIsElEa4jQnR64kSzmRBqttiNOMVNMQpycn3WEhmhbZDzPXyqpWiVyiUCmlsk499YqqzBFSPSuquZ0Xu7WK
2zmh26qowIekE/KgwqMmec9RvH7nJexXs1JNoKpfJR0toeiSBfRUfUDbZN4ClUZ99ZiXrdNqV6Z+WZJWqzZyf9N26Bzc3SqPat5K50F5zEEyPo6CkZ0/6I72
G1Q3u9IZB7bkvGIHlWsTlnstvqeAiBIdyhahIpKGGhTUbK8JwdbnGoqUAkIwKSYEfAzzB1U/XAVv+cwUvOGjkH8jd3j2Td1Q0fRkBgh2CKBnr3Z4lkxfaW2a
KRaeFsVQ6+0IY7NpOjoovhc4up4OHsEfiufWdhOktxQ6z12mPhv0eTvsCJu3HO8puwUaVh5LT3M4IzXjTsbgRcXqKo942nFiO3PKhlTbgO6t0vB9G7XttNvn
+73z3ZGuLK1Y9uTy1pL1hviu/V1doi+aGoVMRyvQ9EfurVITZHu6+tr4/L2UDsAZRUC2m6uvpkfuZirqZ7p5y/X3mN2sLsznpXm+7gZ9sUyleSyavQE1CnXv
689Io6HIowGizpeAkSdSuxjkRWCcziKsWR1hVuf8FLSqLnMWwyIXMoLM2xj69836+rXmFA0PWLWubXjAanW1w8NVa+geCqv9Qvd7enMe8z2vKEPm/d9UYk+d
qfgbMBWb4lspV+H79PCkn+9rabI3TK4DXn1qTXU5DKU25nc/tRB8RzwTNW6yKTp18Y0S5dBm86lFBk+ZXVQxI69ei77VO7E495BiAfYNUB6oIx2QPhh9NJAN
YpSg0xQ7WWRcSWRic1s6g9RgutnlF91FNL8csIJLrylyJECnGXZcaHGTQmCGIrT5eTE2y2EUCOj10b5hbx4sgQ2R/Vp3tZEuHWILnBVadTZ0s1cP+bVubBRt
B+X2lz5cufN4bleWqXEh00x4u/C8kXJrkuoqnk3j2mSXqwjHn6u7slNZRk32rbLU/QgdVLyZ6lwVWf4ROqa4MdWxKhqCz9+xlP+SHaukd/jMR0Oagm6ncK9N
AvdwZ0pjGmsZDwCNfvCP/XqVaiTzWf2jhzh7f7iB3PWM/uEGcNez/EcbwJ3P/B9jANsZNuxvksP7G0dZaIRjhSIkNSkrLYh0aCJne/gLrbqGRCr/nVRTVOuO
thyfq/PZ8hkoFpThe4VzhakHuVt/q2vF1+10geNEqg65Y2cr6d4rdhRFeKOnBd4RqUbkjj2tpOJft6dFLhCpUuRuPa1mSVirp/cRFSfwbgKi4iTj6MC1Gypg
/oNPupZL8x46YnJn3JE+i388HW+589id1Lkaz1au+9IK0bysdoBRKtH7628/d/fWVNh+jm6lSsX1NbSfu1/rqmQ/a7+qE5pCPdNtHbqTT+yd676TF+RaDdzB
j/bulVf1FFyn8qoefNt3uxBkGEZ5GCbrwldtqYdNxgbbWMKXIZhkNnLFKnqYC2exCuFd6rlwzSoVQaz0yljN3iHbSpESMHZBo1OvIy6qlYZj86067rQYlkfo
SILwPIUchF8Z2EF8ZMD6pA90dD94yvMKjnM6tKJRRua/o0L8i0pxJF+t7F+tGqkpR75Hub1Zwqo3lBsb/hKp2xv9toSw8JWRPEfv4juIWhuHQzcO/Wv3Vy+5
HLtx4gUX1OfS11QPsnwquqGS/8e4k/X+0Odcd/8gJbQRQNJWemgV3zQYamuEMRS5/VwXz79VH21xsgpXj/QFfJ1rNxsNVyNNNMA+LNxoNsfYsmWAOul/bTYA
SwJisuriInQV2g+hfHAiDFBHS/21zC6BkV2tFGqjs9ludjZfiBj3EHTbS1qoPM7gbMOTE0ilAXAb+4Pjk95Rt64wEjPYJ53vt/KgIxM/nF6JGjlhNFRYGJGg
htg9GneHDY7sqhN8iEQVwy8B/iRcUugdRgWG0dz2hePaDr5fMH46AnwgoImER0mxYtMUrIwxHNO80PbgTK56a2K+jKlJmsdpGEP2UXIhwSBqiNjEHUdKdyC+
R4P9n8/HvePu4HQsmh2Gdjjo7h7gm5NhbzDsjd+L/mB4vHu0fQuFGVvloLBPAHlVAfIYcQbOAax8S+wDYgnE3NLvlUB5GwZgMK/PwR4rfKwWQmnQU8pOIbKP
VWYKHbBZrh4gcW/0KEyazooDZxqzDX/yYkLwCcQUeowHFHZ47GLAK2GkRCoRjMDENoyDpSMBgvmpHwovcFwIgMWUshMI87QdByL1e8IJAwvTbnruNVYcwYmw
Mb+smIWR8BhKoGddE3WhCpYxTiOcKijVaYsb144wyPu7drv9TKVF/ZfYdQAO6euvNsg+hbvBuQnsuTclFBDL8NHSJnC92YYXX3+1gXC/5Odl3suG1xVnZChy
/mJBqtz/Ky2giLhsrMgpLEWpK3IM095KwA+jrbqBOlz8ZendKY4H/e57gYXS0MCsqRw8bbct5TjBMZMbhbAf6QJubzz/9mNkIy6cQq/bFDXARppgeLZ3RVs2
9iY+dIYZUAR0qEMoJK1/c+FGc4+ituEeBcgy3tN8xR3s0cUQXIB1NgWo+3gZ+i5SZolkATHCBIkBqA0fw+gKzK5OyKkcNxRrLMcqmeMsxKbCD+ODaFy2tbTH
/1HfVhcOg8u5yTIKEDiBr+CSHHBfDC6KWAdPd0PPMydznmlMgwGYZhMKPOI+SLwwRRYZZlYRzK+/2lBXtOP6LsBk8V1vrlOaRlxCrlBxmQOM4TBMODUiRsi/
NBRUAwXEU7MfKacXbdDR8e7RUXeIaBgIy7pc4FUGlJPr5McHAO1Vc+ybuL5N3GxI4AsNQiAI3As7AQgxxM5oyJFxqwTM0kppmRenyBlwvXuBiJMb3wUmT3E6
02USzmaI0RLOFwDSAlhdNpVsdjbbACAJCTGFjWDawMZQg1yeYR8ogB+5nd3+29Pdt12xFwEmziU7H6jAdGPI+9g8DpyQsugOKCtDe58VGn1zPg31b35i04/y
c67FbhtVvioqPM62LN3KigrL7OWH5WN6DZKEmVvsATiKNC2BQbCLQYJvRwguuJr7lu45V3Q194v6nX2s3819K9VVqW38CtIslXhxARNqYLyLtmiWTnUj5S4h
1ApZXgoh2tZRMUvuMqJRPJGZm+HfHfk8k2yCkDuSEHGdAhH6DmNDxwghWAVvWs0dMruDK/ByQkDLJAS4mqkPtLsljtwEeM4YMP80fhgZiKXnJwQWpaQWYCtR
0eTjd5JESV4YUUddYArsBNnYmJtDnrel4bjPQ8eb3WTPxtdfbSg0yO+3GBfHcxiDaIY5OCY3IsRcecJzSPSE6Zl5PgBRGWBLztbXX23QmKILQOqFmwbSBzB7
bfNgj3o/d4X1Desx5nZwTkCGEGYlAU74TsMqFCFPWugyplKQMsDW119tTCJ7euUCXmL2FEp3NeRdggsFiWMz6BHN1NdfbRyF4RXwVHJumR1LFMKjTCVCJeKA
eR99wiXjX8D3g4ytrox9amMcQtYjun3hfY24+LNef/zBRFChVGf4VQ4O5DvJEp8BmHn0QTHmZ74bXCSX/EBAPggh9BQiRj/gJR97+JPWkCcD5x2eNjLP6d9z
zyl6Obc/nVMX4K2KU9Wa2RBiynVvwPdadfhbr2GDq+D0g2fxTfyhJRdriu+J0E5btF/PPbDH6Xlw0tSFK3RoFK4lRN0cDQwBtBdicDqWZsIHGI31LHPJWPmR
VRiYgXdY4bItu2shKQsEoFpWmlnFwn1TFwgNG8j5AFNofo+InUwxtXN4CPmXqb7AOCLH9qepfkroUNAmHedfE5po7ojtg0bxKAwX8gwQhmfmHZgQRMHX3HLm
rG2XlTxyg4Jm5CvZw8Lua6lijnf/Abgx7Fysn1A6v4f5rzEeXQipbpGYqplRgqE886UZOCAvfX3wOxrVYcthdsg7itCkzgImhWOF9AFippq94jwcCPRqNGtZ
kmGyLHKXQAWqVJw8EyJ3cKpvc9TdQf7nFXqS4k4x4upn7FKJdgaSPe+eHo2LcnSW9lbHd/2MXV6lNNL7LZ5pyQHE6p5LNdNn7bfSZRF1YQFjZY8eoT+FGq+S
TjGE7ufs1AoFXtlMMTLvZ52qMsVhcZ8k3u9n7NIqfWVxp5R68nN2q1wHSjqC598CL/yP46NthZmKwISkp0wh8QGT7sV3m3XRxPcSoRCFDlt8vISM8oC63kSs
yAVo6WV7rHIhDPOLpR3ZQeK6TvPa9j0HmuZojqI5KtXzfs45u025nFKKEn4i90j6rpLMSv8nKf1O+udb9Ln/9mJ7xuZ1m3xbpoV+iDRkG/fIgqbrC55Mnuua
PE/CxdLXbJwrTJxFErkuCT+UIW5jo9aT+Gaab8yGsrrlnSlN/8VeBqfO9CJU72TWK92Vj3+V0i5+r+6DepFHj+HQI4+DcuwBwfBfltWwrC2QDjVvH5V0wYKM
gRqXh2xe5rszevfB+PIOLjupQwtKqbrbDmZr0Bx36LfuusNPLPDesRrpT61/ppPS+h38vN1bu3PKt+qzdE7LzqY5aa3b2dQ763N01vTbWuWwRQo4dZGWENTv
6g0kdukZQ5Kp7loe123j52KlYd5p9Q82L6TuEXRjU6xB/2Ad57OMW5WVNdg0mydDgKPRiHEFW8WGYaz4E9orsmDPbZGbxowhQvr14IYcBCM0y/966QbkVxqP
Q8otDPOhsx1P/Mgd+BFzMXlmwSSw0guCN8Lzb40MbTJr2yyUyU1A6gLh7JIzCaIfZUGCMb7cIUFBmlMRbEfe7EZEYMXZ0lIPNtGzCSunFIlpylBOtQjdqMsY
e+P0Pv92FxJuKG8Tit63Iwf9ThoCM+BNwK/wo6ucGHTXTDDGf3R9X/pHGewHeC6pzJIG/1TMi/zLalhbOh+ildN4EK2kxnnk/ZHNVpSPt/pYY8nMktIJPC2Z
smuZOtllWa805eXSsrS39B+ZX9mf6ncVx2b+xvRvljFpppczM43K1Zm6mc6ndoHefoOaV6h5U+YuyXtPQbXr8wHnpnHbFVr1Dq3owf38W/g/ZG/R3ZDhdG8r
N2wjUyIREDp6effnVYoFgBGRCVSNvK1WJpmqaLUgbXBhVkHBOS/YCIQVk9/N3A4cS1x5PprhMS2gkaKDCQ6b52mcNGiyGKNPaBKSn5ysN03nqmVmvAyXsStd
nNArryWGLiRUDEF7DboEoF5Q9GiwZ64edRbNx9Ao6h1kPkDQcKFbIGnHlvHS9sX4YMQktjmJXPvKjWKyoFPfVUfJxMzZoggLBZM3L+lWwDvF9TAj4Uf7RoGf
fEE5xgq4npXZxMTzb79Bb9s5+Gn5AAlj++Ib5SNJ6WagM4vIC5JZc24HF74rc/jSLTrneSq6o5tJ2DT3mAygiWA3wO6QeyHV0pZok0wNXu5SW3GtVb/Y7na1
FV1ueIhlABYmuuTj2D89ou0bq7Q1AaRZCpoTLwDNf5r8h3tA1cHOpayYpUkx8d6HqrW0mKLGjElKRuoKzicdZP4+S4XqepUg53a9QbHMRff3LS1p0UfrtaSp
a+7EART167Z/C2/8O/V7vainMjagCiOwURTetFH9gnyUK7LwktRvydw1eRupQdoibD8ONXJD9D1y0exrOoGvCt0wtch512MO7Xj+rejObc9/zjMwuWnCT+L/
h93jwS/dA82XndJFDfG42767RfmhyT1OXkm6hh2SKgLZeQ7+6gBM2xAzL3C84EIlM4Ysx+DpypnaT3q9OsU4AUnYH/0i7CSxp5eYsQvucJQnmtPQgbT1uAVa
YXQBHlaQ56whZKJymqcEsMm4JVAinI67YndEyX0HsDo7woptC+5dm5KWBWIZ2MvkMoy8f7qOmEZhHDehBcdObOFeQCviGaYm9Hz3whVuPLWZAIYBciE4kEn4
iWeLlxCuHUAwA9bHEdeeLbkY6ZKzY9Fes+oqgaDhYq+KoTXL4pTu9mKBzQAZdqdpkJcbuS1xEKJrbOR6kFjbWU5dXC51eWk53RqYa9gNEoiGgaSRlCR+6i1w
ODL1WhBq88hzdwKhZxiJJp4RD4jO4jF7bGM8DmwNYk3QCXKPeK6p5pJLw4wbYnrpTq+ENxNppuXYTYA2xBSMQz51HFMwODx8PujLPPTjZRT0IWGyNx2CZIss
3yDQ8l+xtr9/etwd9vbPh5DqcXdvMByLQX9bnQu4DYfledK9GUDQcSZIb1YX43e9EXrsc6+8RIQB+HNiojqbY4BQICZ3csXP2VjYDWDwjlgGSbgEZ8mW2HPj
pOnOZmGE4QAyDgTTTkJYHppLMQWcEfjB/B9Mxj8W+3NnBP1Wyeo7WYWb1KxB4j7vAhrQE9eDpoMcYkHTcth7ezrspv7RBfW3U3UUZ7ofUKJ7oweaV1FB+zGq
CfhzEdL3qie5rnDAd0lzbalSyfr16sMkT9miZqW+w2E9hRdRAsFUaKBUjOUBdMUe1HpHft0d9nv9t1sQ4MohNlH51muKhe9CPlfHi5EuIAkOlrbv37Ru9T/G
nf1Ok3IKIlU5JARDUGmD3xIVwpqnGsSz0scNLayl3qJT/2TMvIcxU8UuLBfir+CnytRylVFT9A5rqRtoJe/Wc4hA8j3nKLzwAkh/rcVW0LWM//G6Ce2/Ag19
3zoYDk4k3nzlVjHbtqqWDm42BrWaq242NGSjYn+EyEe9Vpu+XeQyz0eJnXhx4k3jtfuQr2rdPjmT83hxj47Q9+u2vs90HRmkA3dmAy+0fmcKq1u3b8gWAjm/
R4fSOtZfn+nUh50/C++zSKqSdfsRhEm0jJP1+8AVrNv+MYVg9CBCe/1O6LVsP0RXyFXrYTpEdT1It45dO15G7sP0iytbu2PvXHuB5sL1u6OqWLsTEOUEKZ3X
74Os4Us4yY4N8ugsjPDGJTJ0XoGWlX+3cuLj3/zzSztwfBc49Ws3Ss6T2xe87KuVTQHcy3nkApt5ThEttwyp4IO1N1G8CPZB/My3WH0FZR33ubC9f2amVtz1
yvb+6X79VbMJ9oSJ7yX/pFCKz3eD3+8K3yYJQbJ9ejdFxX4OXU43n+2bzqZW7aSqjDu21swd2Ik9sWP3ASYtW9Vt3ZLlR9Nw4TrrLGGFGpgzX2tq9vb37zUf
8P191uYovOgFs3Cz3dm8Rze0Wh6gM/fvyH06sbCjxJncow9UwfbaHRhH9tQFeWd5n52h1UL7c83eOJF37d5zVVQd9+oJ2mSPwot7dERWcZ/9MQtwat+6ScnN
X7k3mZpW7xhtNt0ZqPNvazn/wfpbUnph32dDqjrW7wYo2bzg4tIDreDNPfpiVrS9/p7sSUPur7Z3r4vNrGj9KZo82Bxlalq/S4c/9wcl0mzlzqg67rFWo9+W
rvtP9/g+R1bVcY87HzgqsJ6BXh106PfZNrm6Cpdp7M4XB3u3dAsh4ZZxTmEo7tShtJb73X/jm4V77+sPK4Ed02wmOv//pIK/hwp+1/cRNm2Vyv35t2IcJrZP
pkBv7m4hyKfvBa70p3Fw8vFeaiAyC+KMZDrtxeAmR+5pms2QcN7QpylG/DcvcDV7X+V1tVJVd5zYEZhoi5esA24fb7AMjEahCFkNkeA4y1daqKXmVTbqSZGJ
aJlja3ul83v5Qsm5B+kODbsDTKwLtjKiVfj2/wPAlVTo0JMMAA==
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
        Sha256 = 'efd16eeb0478b8d7f90f16556db0559e47b61182f8a24bf446084911100de0fe'
        Source = 'BPScripts/03. dba quick view.sql ffedb320'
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
AAA=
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
            options = [ordered]@{ readOnly = [bool]$Opt.ReadOnly; pack = [bool]$Opt.Pack; tag = [string]$Opt.Tag; targetDatabase = [string]$Script:Target.Db; targetSchema = [string]$Script:Target.Schema; updateOutdated = [bool]$Opt.UpdateOutdated; useLatest = [bool]$Opt.UseLatest; upload = [bool]$Opt.Upload; updateExisting = [bool]$Opt.UpdateExisting; removeAfter = [bool]$Opt.RemoveAfter; anonymise = [bool]$Opt.Anonymise; planOnly = [bool]$Opt.PlanOnly; encrypt = [bool]$Opt.Encrypt; trustServerCertificate = [bool]$Opt.TrustServerCertificate; windowsAuth = ($null -eq $Opt.Credential -and $Opt.Entra -ne 'Mfa'); entraMfa = ($Opt.Entra -eq 'Mfa') }
            scripts = @($Items | ForEach-Object { [ordered]@{ id = $_.Id; file = $_.SqlFileName; sha256 = $_.Sha256; source = $_.Source } })
            servers = @($result.Servers | ForEach-Object { [ordered]@{ server = $_.Server; connected = $_.Connected; version = $_.Version; sysadmin = $_.Sysadmin; engineEdition = $_.EngineEdition; ok = @($_.Ok); failed = @($_.Failed); notApplicable = @($_.NotApplicable); created = @($_.Created); removed = @($_.Removed); settingsPutBack = @($_.SettingsPutBack); plan = @($_.Plan | ForEach-Object { [ordered]@{ script = $_.Script; kind = $_.Kind; object = $_.Object; action = $_.Action; text = $_.Text } }) } })
            reports = $reports
            files = @($result.Files | ForEach-Object { [ordered]@{ file = $_.File; server = $_.Server; script = $_.Script; rows = $_.Rows; columns = $_.Columns; sha256 = $_.Sha256 } })
            errors = @($result.Errors | ForEach-Object { [ordered]@{ server = $_.Server; script = $_.Script; error = $_.Error } })
            cancelled = $result.Cancelled
            settingsNotPutBack = @($Script:SettingsNotPutBack | ForEach-Object { $_ })
            upload = $upload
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
    foreach ($c in @($Ui.Check, $Ui.Servers, $Ui.Scripts, $Ui.Update, $Ui.UpdOld, $Ui.Pack, $Ui.Remove, $Ui.Anon, $Ui.Latest, $Ui.UploadOn, $Ui.UploadFile, $Ui.UploadBrowse, $Ui.TargetDb, $Ui.TargetSchema, $Ui.ModeInstall, $Ui.ModeRead, $Ui.SqlAuth, $Ui.EntraAuth, $Ui.Encrypt, $Ui.Trust)) { $c.Enabled = -not $Busy }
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
            if ($Ui.UploadOn.Checked -and -not $Ui.ModeRead.Checked) {
                $msg += "`r`n`r`n" + 'UPLOAD is ticked: after the run, ' + $(if ($Ui.Anon.Checked) { 'the anonymised sp_triage results are' } else { 'the sp_triage, sp_Blitz and quickview CSVs are' }) + ' sent to SQLDBA.ORG.'
            } else { $msg += "`r`n`r`n" + 'Nothing is uploaded.' }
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

Add-UiLog ('sp_triage runner ' + $RunnerVersion + '. Scripts from ' + $BundleSource + '. Nothing is uploaded unless you tick Upload; results go to Documents\SQLDBA-Runner.' + "`r`n")
[void]$form.ShowDialog()
exit 0

# SIG # Begin signature block
# MIIoTgYJKoZIhvcNAQcCoIIoPzCCKDsCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCB/Z6PgHqKULsCG
# WiG+PR1bzxwbpfHqYyQOir1HBnkORKCCDPgwggY3MIIEH6ADAgECAhBNCqGd6cYB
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
# gjcCARUwLwYJKoZIhvcNAQkEMSIEICeaHgi7bwKNRF81xiR1wjPTahLH55GI3OVY
# /2KHE1VvMA0GCSqGSIb3DQEBAQUABIIBgJnEQcGqdm+LQyKrW9FmQSoekC+LVrYO
# F2zhFnWNIvGKM38jDiMJiWszIoMDBS8A8EHNj/EcFd/HmMdYEsuikBeJvuPiokAi
# WVGQADB/NRxsg6Zik2F/kk5mtqq61t1z+4m4sedK44MvE9r+T8vf3B5s/YFLvw7T
# RUDdmRWehPxyXJSZZ45GdcVMJEJqPY/C/VRXAz4Xp8wZM8DibSEfFxJ5eBP26FLg
# E8yE24O0Vp2hweVNtlRcNNZ43ocgEeqaSOXs0qz6mvC2oqCIgdDRf5//Rc4i+05R
# v7uvsg4XKYoRxmoLjyBq6OUfCP2TIb2EpEReK3nTJM+5NPM2+6uzJCpOpFESSgJM
# qObkWSKvyIN2srhAwc29a5S+Hkd9W6vyq+8+GTyirODlyfhwGCNengR3kfqioItB
# bIh0zYMexVJFLIHu8MXjl99SnqCmloOBdSF6v6Xv3yHVf96kg2Dem/0T/vCli6W7
# W5cfqJTa3ub1df8GgQPukRD62ayPmo1/t6GCGBUwghgRBgorBgEEAYI3AwMBMYIY
# ATCCF/0GCSqGSIb3DQEHAqCCF+4wghfqAgEDMQ0wCwYJYIZIAWUDBAICMIHOBgsq
# hkiG9w0BCRABBKCBvgSBuzCBuAIBAQYLKoRoAYb2dwIFAQswMTANBglghkgBZQME
# AgEFAAQg3VjSwq4Gf4rLiQqzo9NR6lKYfJfa9zTKOCNBqIaynFwCBwqofHlgyjkY
# DzIwMjYxMjE1MDk1MTQ0WjADAgEBoFSkUjBQMQswCQYDVQQGEwJQTDEhMB8GA1UE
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
# hvcNAQkDMQ0GCyqGSIb3DQEJEAEEMBwGCSqGSIb3DQEJBTEPFw0yNjEyMTUwOTUx
# NDRaMDcGCyqGSIb3DQEJEAIvMSgwJjAkMCIEIIW+kOEK0kONfMkotq9IsJqyCBd8
# 7PiwEmxY05EFJcQ8MD8GCSqGSIb3DQEJBDEyBDBnoAiVR3aYLwtGvnDlkom5/4cq
# PFDZzn0omFYRTxqfevbcrV21XRGS9bOp5dl8tQQwgZ8GCyqGSIb3DQEJEAIMMYGP
# MIGMMIGJMIGGBBRXFGhBDKha80JO+RZKUTYQ9NONmDBuMFqkWDBWMQswCQYDVQQG
# EwJQTDEhMB8GA1UEChMYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEuMSQwIgYDVQQD
# ExtDZXJ0dW0gVGltZXN0YW1waW5nIDIwMjEgQ0ECECjwd8EcNr3+X3QyR3AnLgMw
# DQYJKoZIhvcNAQEBBQAEggIACoi4BWDxHBQuKnBYDJsQFwitYvXpVvB6VdZlJF7R
# XU9oFFZhoXaVHInE/Uh7aaBuu12nJ0aIE2hN9f+8IU+ix3VaWLW7DY95rHzSicLy
# /kQROuh8LnledZEQiFhXCHq4q3+EEaC1FaCM1D8p5ufRVpM9P30JiXcIFvt8z/ky
# O8QREEtNCK/euVxIE3p05C+EglRqajOurARTaScWgJYVLSwyuE/JyaVpXHyJXoIs
# y6LlEkuiSBKQX8w/hIytWXkOy7IfYfJnJ2WtZI6NU0nnAR4PwlLwUL3OZbASd4UU
# rGoT2LreoHuAzCodmGmGSTsnFL7gXmwaUqD0SLFwZvH6XLoBxkpI3aOpb/JElEOX
# lbHwDOah+9tS8xMbdG2kx9MzHSyCKrObjTEUvV3Fl9t1IErI46v8ECtIDyfgPUec
# 8QrEndeyK7lMt8ZWFbwBiRP+ZdiZiw+V+jXYdlkOBDTekGFiji3ubRvhB5CEmOgt
# BLiQAX/Me3Wyifn+c0p1gjfsKGAabgnT3npL+28p9dqj0qluaREGnl4dUgeg7Oij
# xbUKmMS649dY74BcOhdRUNfiECbwAWurBTu+3S1lu02t7j4KzLA6Iez+DDbkebOI
# sjoyDOj7qWGsnx84OPkS6FASiyuMdHmkHnk98reK+IxY+2DGEiMreoaFVsRNjF3O
# ACo=
# SIG # End signature block
