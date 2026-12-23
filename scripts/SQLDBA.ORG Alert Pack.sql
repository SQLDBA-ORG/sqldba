/* SQLDBA.ORG Alert Pack: install, remove or report the SQL Server Agent alerts of the SQLDBA.ORG service.

   HOW TO USE
   1. Open this script in SSMS, connected to the instance, as a sysadmin.
   2. Change the SETTINGS block below, then run the whole script (one batch, no GO).
      @Action = N'Report'   lists what is installed, missing and the server's own alerts. It changes nothing.
      @Action = N'Install'  creates the alerts that are missing and links each one to the operator.
                            Running it again changes nothing.
      @Action = N'Remove'   deletes our alerts and their notifications. It leaves every other alert alone.
                            Running it again changes nothing.
   3. Read the summary it returns: every count, and the number of changes made.

   WHAT IS OURS
   - An alert in the alert category 'SQLDBA.ORG' whose name is one of this pack's: it ends with @NameSuffix, or with
     ' (SQLDBA.ORG)' (the suffix of every earlier version), or it is on a pack condition and holds the start of that alert's
     text. Category and name must both hold: Remove deletes only those, so a client alert is never deleted, even one filed
     under our category.
   - The alert category 'SQLDBA.ORG', removed once no alert uses it.
   - The operator named below, only when @RemoveOperator = 1 and nothing else on the server uses it.

   ALERT NAMES
   Each alert is named '<alert text><suffix>', for example 'Sev 19 Error: Fatal Error in Resource (SQLDBA.ORG)'. The suffix
   puts the alert first in the email subject, and a mail rule can filter on it. Change it with @NameSuffix: empty, or 3 to 40
   characters. With @AddServerNamePrefix = 1 each name starts with '<server name> - ', so the email says which server sent it.
   After changing either, run Install again: it renames our alerts in place (same condition, same category) and never makes a
   second set. An alert name holds at most 128 characters: a long prefix and suffix cut the alert text short.

   TIERS
   Page alerts (corruption, I/O and memory failures, a full log or filegroup, an AG that stops moving data or fails over, a stalled
   scheduler) email at most once every 15 minutes each. Digest alerts (worth knowing today, not at 3 a.m.) email at most once an
   hour each. Deadlocks and blocking are not alerted: the built-in system_health session already records every deadlock graph.

   EARLIER ALERTS
   The SQLDBA.ORG hardening script named its alerts '<server> Alert - Sev 19 ...' and '<server> Error 823: ...' (or '<server> AG
   1480: ...'), whatever the words after the number, and SQLTriage's alert fix named them 'SQLTriage Alert - Severity 19' and
   'SQLTriage Alert - Error 823'. With @AdoptEarlierAlerts = 1, Install renames such an alert to this pack's name, files it under
   the 'SQLDBA.ORG' category and sets its tier's throttle, but only when it is on the same condition. From then on it is ours:
   Remove deletes it. With 0 they are left alone, and Report lists them.

   NEWER PACK VERSIONS
   When this pack no longer lists a condition, Install deletes our alert for it, and turns its error's logging back off if Install
   had turned it on. A newer version run over an older one ends with exactly its own list.

   WHAT IT DOES NOT DO
   - It never changes or deletes an alert that is not ours. When a server alert already covers one of our conditions, SQL Server
     refuses a second alert on it, so Install leaves that condition to the existing alert and Report names it.
   - It skips an error number this SQL Server version does not define.
   - It does not set up Database Mail. Report says whether SQL Agent has a mail profile; without one the alerts fire but no email
     is sent.
   - It stops, and changes nothing, when SQL Server Agent is not running, on Express (no Agent), or when the login is not sysadmin.

   ERROR LOGGING
   SQL Agent sees an error only when SQL Server writes it to the Windows event log. With @TurnOnErrorLogging = 1, Install turns
   logging on (sp_altermessage WITH_LOG) for each error of ours that is not logged, and records each one as an msdb extended property
   named 'SQLDBA.ORG WITH_LOG <error number>'. Remove turns logging off again only for those, so the server ends as it started.

   Works on SQL Server 2016 to 2025 and on Azure SQL Managed Instance.
   The alert list is the one in 'Server Configuration and Hardening.sql' (@AlertTable). SQLTriage's alert pack runs this same
   script; a test keeps the two lists equal.
*/
SET NOCOUNT ON;

/* ======================= SETTINGS: change these, then run the whole script ======================= */
DECLARE @Action                   NVARCHAR(10)  = N'Report';          -- Install | Remove | Report
DECLARE @OperatorName             sysname       = N'SQLDBA.ORG DBA';  -- the operator the alerts email
DECLARE @OperatorEmail            NVARCHAR(100) = N'';                -- needed only to create the operator
DECLARE @CreateOperatorIfMissing  BIT           = 1;                  -- Install: create the operator when it does not exist
DECLARE @RemoveOperator           BIT           = 0;                  -- Remove: delete the operator too, when nothing else uses it
DECLARE @TurnOnErrorLogging       BIT           = 1;                  -- Install: write our errors to the event log so the alerts can fire
DECLARE @AdoptEarlierAlerts       BIT           = 1;                  -- Install: take over alerts an earlier SQLDBA.ORG script or SQLTriage made
DECLARE @AlertMessage             NVARCHAR(512) = N'';                -- optional text every alert email carries
DECLARE @AddServerNamePrefix      BIT           = 0;                  -- 1: name each alert '<server name> - <alert>'
DECLARE @NameSuffix               NVARCHAR(200) = N' (SQLDBA.ORG)';   -- the end of each alert name: empty, or 3 to 40 characters
/* ======================= END OF SETTINGS ========================================================== */

DECLARE @LegacySuffix NVARCHAR(20) = N' (SQLDBA.ORG)';   -- the name suffix of every earlier version: an alert with it stays ours
DECLARE @Category     sysname      = N'SQLDBA.ORG';
DECLARE @LogMark      NVARCHAR(40) = N'SQLDBA.ORG WITH_LOG ';
DECLARE @PageDelay    INT          = 900;   -- Page tier: seconds between two emails of the same alert
DECLARE @DigestDelay  INT          = 3600;  -- Digest tier
DECLARE @Server       sysname      = CONVERT(sysname, SERVERPROPERTY('ServerName'));
DECLARE @OldServer    sysname      = @@SERVERNAME;
DECLARE @Edition      INT          = CONVERT(INT, SERVERPROPERTY('EngineEdition'));
DECLARE @AlertMessageOrNull NVARCHAR(512) = NULLIF(@AlertMessage, N'');
DECLARE @Stop         NVARCHAR(2000) = NULL;
DECLARE @Note         NVARCHAR(2000) = NULL;

SET @Action = LTRIM(RTRIM(@Action));
SET @OperatorName = LTRIM(RTRIM(@OperatorName));
SET @OperatorEmail = LTRIM(RTRIM(@OperatorEmail));
SET @NameSuffix = RTRIM(ISNULL(@NameSuffix, N''));
DECLARE @SuffixLen    INT           = DATALENGTH(@NameSuffix) / 2;
DECLARE @NamePrefix   NVARCHAR(140) = CASE WHEN @AddServerNamePrefix = 1 THEN ISNULL(@OldServer, @Server) + N' - ' ELSE N'' END;
DECLARE @TextRoom     INT           = 128 - DATALENGTH(@NamePrefix) / 2 - @SuffixLen;   -- characters of a name left for the alert text

/* ---- The alert list. A test keeps it equal to @AlertTable in Server Configuration and Hardening.sql. ---- */
DECLARE @Pack TABLE (ID INT IDENTITY(1,1) PRIMARY KEY, AlertType NVARCHAR(10) NOT NULL, TheNumber INT NOT NULL, Tier NVARCHAR(10) NOT NULL, AlertText NVARCHAR(115) NOT NULL);
INSERT INTO @Pack (AlertType, TheNumber, Tier, AlertText) VALUES
 (N'Severity', 19, N'Page', N'Sev 19 Error: Fatal Error in Resource'),
 (N'Severity', 21, N'Page', N'Sev 21 Error: Fatal Error in Database Process'),
 (N'Severity', 22, N'Page', N'Sev 22 Error: Fatal Error: Table Integrity Suspect'),
 (N'Severity', 23, N'Page', N'Sev 23 Error: Fatal Error Database Integrity Suspect'),
 (N'Severity', 24, N'Page', N'Sev 24 Error: Fatal Hardware Error'),
 (N'Severity', 25, N'Page', N'Sev 25 Error: Fatal Error'),
 (N'Error', 823, N'Page', N'Error 823: The operating system returned an I/O error to SQL Server'),
 (N'Error', 824, N'Page', N'Error 824: Logical consistency-based I/O error'),
 (N'Error', 825, N'Page', N'Error 825: A read succeeded only after retries (read-retry)'),
 (N'Error', 832, N'Page', N'Error 832: A page that should be constant has changed'),
 (N'Error', 855, N'Page', N'Error 855: Uncorrectable hardware memory corruption detected'),
 (N'Error', 608, N'Page', N'Error 608: No catalog entry found for a partition ID (metadata inconsistent)'),
 (N'Error', 610, N'Page', N'Error 610: Invalid page header value'),
 (N'Error', 692, N'Page', N'Error 692: Internal error writing a fixed column value'),
 (N'Error', 802, N'Page', N'Error 802: Insufficient memory available in the buffer pool'),
 (N'Error', 808, N'Page', N'Error 808: Insufficient bytes transferred (storage or backup problem)'),
 (N'Error', 701, N'Page', N'Error 701: Insufficient system memory in resource pool'),
 (N'Error', 9002, N'Page', N'Error 9002: Transaction log is full'),
 (N'Error', 1101, N'Page', N'Error 1101: Could not allocate a new page - filegroup full'),
 (N'Error', 1105, N'Page', N'Error 1105: Could not allocate space for an object - filegroup full'),
 (N'Error', 9003, N'Page', N'Error 9003: Log scan number not valid (possible log corruption)'),
 (N'Error', 5242, N'Page', N'Error 5242: Inconsistency detected during an internal operation on a page'),
 (N'Error', 5243, N'Page', N'Error 5243: Inconsistency detected during an internal operation'),
 (N'Error', 5250, N'Page', N'Error 5250: Invalid page that cannot be repaired - restore from backup'),
 (N'Error', 17803, N'Page', N'Error 17803: Memory allocation failure during connection'),
 (N'Error', 17806, N'Page', N'Error 17806: SSPI handshake failed (integrated security login)'),
 (N'Error', 17826, N'Page', N'Error 17826: Could not start the network library'),
 (N'Error', 17883, N'Page', N'Error 17883: Non-yielding worker on a scheduler'),
 (N'Error', 17884, N'Page', N'Error 17884: New queries not picked up by a worker thread'),
 (N'Error', 17887, N'Page', N'Error 17887: IO completion listener non-yielding'),
 (N'Error', 17888, N'Page', N'Error 17888: All schedulers appear deadlocked (worker threads exhausted)'),
 (N'Error', 17890, N'Page', N'Error 17890: A significant part of SQL Server process memory has been paged out'),
 (N'Error', 1480, N'Page', N'AG 1480: Database changing roles after a failover'),
 (N'Error', 35264, N'Page', N'AG 35264: AG data movement suspended'),
 (N'Error', 35273, N'Page', N'AG 35273: Recovery bypassed - inaccessible availability database'),
 (N'Error', 35275, N'Page', N'AG 35275: Availability database left in a suspect state'),
 (N'Error', 35276, N'Page', N'AG 35276: Failed to schedule an AG task for a database'),
 (N'Error', 41131, N'Page', N'AG 41131: Failed to bring the availability group online'),
 (N'Error', 41142, N'Page', N'AG 41142: Replica cannot become the primary replica'),
 (N'Error', 41144, N'Page', N'AG 41144: Local availability replica is in a failed state'),
 (N'Error', 19407, N'Page', N'AG 19407: Lease between the AG and the cluster has expired'),
 (N'Severity', 20, N'Digest', N'Sev 20 Error: Fatal Error in Current Process'),
 (N'Error', 856, N'Digest', N'Error 856: Hardware memory corruption detected and the page recovered'),
 (N'Error', 965, N'Digest', N'Error 965: Column nullability inconsistency in index metadata'),
 (N'Error', 833, N'Digest', N'Error 833: I/O requests taking longer than 15 seconds'),
 (N'Error', 5144, N'Digest', N'Error 5144: Autogrow cancelled or timed out'),
 (N'Error', 5145, N'Digest', N'Error 5145: Autogrow took a long time'),
 (N'Error', 3041, N'Digest', N'Error 3041: BACKUP failed to complete'),
 (N'Error', 3271, N'Digest', N'Error 3271: Nonrecoverable I/O error on a file'),
 (N'Error', 3452, N'Digest', N'Error 3452: Recovery found a possible identity value inconsistency'),
 (N'Error', 5228, N'Digest', N'Error 5228: DBCC detected incomplete cleanup'),
 (N'Error', 5229, N'Digest', N'Error 5229: Table error - anti-matter column found'),
 (N'Error', 8645, N'Digest', N'Error 8645: Timeout waiting for query memory to run a query'),
 (N'Error', 8651, N'Digest', N'Error 8651: Requested query memory not available'),
 (N'Error', 12411, N'Digest', N'Error 12411: Cannot load a forced plan from Query Store'),
 (N'Error', 12412, N'Digest', N'Error 12412: Query Store internal table access error'),
 (N'Error', 15457, N'Digest', N'Error 15457: Configuration option changed'),
 (N'Error', 18456, N'Digest', N'Error 18456: Login failed'),
 (N'Error', 1481, N'Digest', N'Error 1481: Mirroring could not repair a physical page'),
 (N'Error', 28034, N'Digest', N'AG 28034: Endpoint handshake failed - login has no CONNECT permission'),
 (N'Error', 28036, N'Digest', N'AG 28036: Endpoint handshake failed - certificate not found'),
 (N'Error', 35201, N'Digest', N'AG 35201: Connection timeout connecting to an availability replica'),
 (N'Error', 35206, N'Digest', N'AG 35206: Connection timeout on an established replica connection'),
 (N'Error', 35265, N'Digest', N'AG 35265: AG data movement resumed'),
 (N'Error', 35274, N'Digest', N'AG 35274: Availability database recovery pending'),
 (N'Error', 19422, N'Digest', N'AG 19422: Lease renewal between the AG and the cluster failed'),
 (N'Error', 41005, N'Digest', N'AG 41005: Failed to obtain a cluster (WSFC) resource handle');

/* ---- Checks: nothing changes unless all of them pass. ---- */
IF @Action NOT IN (N'Install', N'Remove', N'Report')
    SET @Stop = N'@Action must be Install, Remove or Report. It is ''' + ISNULL(@Action, N'(null)') + N'''.';
ELSE IF @Edition = 4
    SET @Stop = N'This is SQL Server Express, which has no SQL Server Agent. Agent alerts cannot run here.';
ELSE IF @Edition IN (5, 6, 9, 11)
    SET @Stop = N'This platform has no SQL Server Agent. Agent alerts cannot run here.';
IF @Stop IS NULL AND (@SuffixLen BETWEEN 1 AND 2 OR @SuffixLen > 40
                      OR CHARINDEX(NCHAR(9), @NameSuffix) > 0 OR CHARINDEX(NCHAR(10), @NameSuffix) > 0 OR CHARINDEX(NCHAR(13), @NameSuffix) > 0)
    SET @Stop = N'@NameSuffix must be empty, or 3 to 40 characters on one line. It is ''' + LEFT(@NameSuffix, 60) + N'''. Nothing was changed.';
IF @Stop IS NULL AND @TextRoom < 24
    SET @Stop = N'The server name prefix and @NameSuffix leave ' + CONVERT(NVARCHAR(10), @TextRoom) + N' of an alert name''s 128 characters for the alert text; it needs 24. Use a shorter @NameSuffix. Nothing was changed.';

DECLARE @AgentState NVARCHAR(60) = NULL;
IF @Stop IS NULL AND @Edition <> 8   -- 8 = Managed Instance, where Agent always runs
BEGIN
    BEGIN TRY
        SELECT TOP (1) @AgentState = status_desc FROM master.sys.dm_server_services WHERE servicename LIKE N'SQL Server Agent%';
    END TRY
    BEGIN CATCH
        SET @AgentState = NULL;
    END CATCH;
END
ELSE IF @Edition = 8
    SET @AgentState = N'Running';

IF @Stop IS NULL AND @Action <> N'Report' AND ISNULL(@AgentState, N'') <> N'Running'
    SET @Stop = N'SQL Server Agent is not running on ' + @Server + N' (state: ' + ISNULL(@AgentState, N'unknown') + N'). Start it, then run this script again. Nothing was changed.';
IF @Stop IS NULL AND @Action <> N'Report' AND ISNULL(IS_SRVROLEMEMBER(N'sysadmin'), 0) <> 1
    SET @Stop = N'This login is not sysadmin, which ' + @Action + N' needs. Nothing was changed.';
IF @Stop IS NULL AND @Action = N'Install' AND ISNULL(@OperatorName, N'') = N''
    SET @Stop = N'@OperatorName is empty. Name the operator the alerts should email. Nothing was changed.';
IF @Stop IS NULL AND @Action = N'Install' AND NOT EXISTS (SELECT 1 FROM msdb.dbo.sysoperators WHERE name = @OperatorName)
BEGIN
    IF @CreateOperatorIfMissing = 0
        SET @Stop = N'Operator ''' + @OperatorName + N''' does not exist and @CreateOperatorIfMissing = 0. Create it, or set the flag to 1. Nothing was changed.';
    ELSE IF @OperatorEmail NOT LIKE N'_%@_%._%' OR @OperatorEmail LIKE N'% %' OR @OperatorEmail LIKE N'%;%'
        SET @Stop = N'Operator ''' + @OperatorName + N''' does not exist, and @OperatorEmail (''' + @OperatorEmail + N''') is not an email address to create it with. Nothing was changed.';
END
IF @Action = N'Report' AND ISNULL(@AgentState, N'') <> N'Running' AND @Stop IS NULL
    SET @Note = N'SQL Server Agent is not running (state: ' + ISNULL(@AgentState, N'unknown') + N'). No alert fires until it runs.';

/* ---- SQL Agent mail profile (a read): without one the alerts fire but send no email. ---- */
DECLARE @UseDbMail INT = NULL, @MailProfile NVARCHAR(256) = NULL, @FailSafeOperator NVARCHAR(256) = NULL;
IF @Stop IS NULL AND @Edition <> 8
BEGIN
    BEGIN TRY
        EXEC master.dbo.xp_instance_regread N'HKEY_LOCAL_MACHINE', N'SOFTWARE\Microsoft\MSSQLServer\SQLServerAgent', N'UseDatabaseMail', @UseDbMail OUTPUT, N'no_output';
        EXEC master.dbo.xp_instance_regread N'HKEY_LOCAL_MACHINE', N'SOFTWARE\Microsoft\MSSQLServer\SQLServerAgent', N'DatabaseMailProfile', @MailProfile OUTPUT, N'no_output';
        EXEC master.dbo.xp_instance_regread N'HKEY_LOCAL_MACHINE', N'SOFTWARE\Microsoft\MSSQLServer\SQLServerAgent', N'AlertFailSafeOperator', @FailSafeOperator OUTPUT, N'no_output';
    END TRY
    BEGIN CATCH
        SET @UseDbMail = NULL;
    END CATCH;
END

/* ---- What is on the server now, per condition of the list. ---- */
DECLARE @Work TABLE (
    ID INT PRIMARY KEY, AlertType NVARCHAR(10), TheNumber INT, Tier NVARCHAR(10), Delay INT, AlertName sysname, Stem NVARCHAR(24),
    OldAppName sysname, OldScriptPrefix sysname, OldScriptMark NVARCHAR(20),
    MessageId INT, Severity INT, Defined BIT, Logged BIT NULL,
    OurAlertId INT NULL, CoverAlertId INT NULL, CoverAlertName sysname NULL, EarlierAlertName sysname NULL);

DECLARE @Summary TABLE (Seq INT IDENTITY(1,1), Item NVARCHAR(100), Value NVARCHAR(400));
DECLARE @Failures TABLE (AlertName sysname, Step NVARCHAR(40), Error NVARCHAR(2048));
DECLARE @Created INT = 0, @Adopted INT = 0, @Renamed INT = 0, @Throttled INT = 0, @Retired INT = 0, @NotifAdded INT = 0, @LogOn INT = 0, @OpCreated INT = 0, @CatCreated INT = 0;
DECLARE @Removed INT = 0, @NotifRemoved INT = 0, @LogOff INT = 0, @OpRemoved INT = 0, @CatRemoved INT = 0;
DECLARE @OperatorNote NVARCHAR(400) = NULL;

IF @Stop IS NOT NULL
BEGIN
    RAISERROR(N'%s', 16, 1, @Stop);
    SELECT N'Server' AS Item, @Server AS Value UNION ALL
    SELECT N'Action', @Action UNION ALL
    SELECT N'Result', N'Stopped: ' + @Stop UNION ALL
    SELECT N'Changes made', N'0';
    RETURN;
END

DECLARE @i INT, @n INT, @AlertName sysname, @Old1 sysname, @Old2 sysname, @Mark NVARCHAR(20), @ThisDelay INT, @Earlier sysname, @EarlierOurs BIT, @Stem NVARCHAR(24), @Msg INT, @Sev INT, @AlertType NVARCHAR(10),
        @AlertId INT, @Logged BIT, @Prop sysname;

INSERT INTO @Work (ID, AlertType, TheNumber, Tier, Delay, AlertName, Stem, OldAppName, OldScriptPrefix, OldScriptMark, MessageId, Severity, Defined, Logged)
SELECT p.ID, p.AlertType, p.TheNumber, p.Tier, CASE WHEN p.Tier = N'Page' THEN @PageDelay ELSE @DigestDelay END,
       @NamePrefix + RTRIM(LEFT(p.AlertText, @TextRoom)) + @NameSuffix, RTRIM(LEFT(p.AlertText, 24)),
       CASE WHEN p.AlertType = N'Severity' THEN N'SQLTriage Alert - Severity ' ELSE N'SQLTriage Alert - Error ' END + CONVERT(NVARCHAR(10), p.TheNumber),
       /* The hardening script's name: '<server> Alert - Sev 19 ...' or '<server> Error 823: ...' / '<server> AG 1480: ...'. */
       ISNULL(@OldServer, N'') + N' ' + CASE WHEN p.AlertType = N'Severity' THEN N'Alert - Sev ' + CONVERT(NVARCHAR(10), p.TheNumber) + N' ' ELSE N'' END,
       CASE WHEN p.AlertType = N'Severity' THEN N'' ELSE N' ' + CONVERT(NVARCHAR(10), p.TheNumber) + N':' END,
       CASE WHEN p.AlertType = N'Error' THEN p.TheNumber ELSE 0 END,
       CASE WHEN p.AlertType = N'Severity' THEN p.TheNumber ELSE 0 END,
       CASE WHEN p.AlertType = N'Severity' THEN 1
            WHEN EXISTS (SELECT 1 FROM master.sys.messages AS m WHERE m.message_id = p.TheNumber AND m.language_id = 1033) THEN 1
            ELSE 0 END,
       (SELECT CONVERT(BIT, m.is_event_logged) FROM master.sys.messages AS m WHERE m.message_id = p.TheNumber AND m.language_id = 1033 AND p.AlertType = N'Error')
FROM @Pack AS p;

/* ================================ INSTALL ================================ */
IF @Action = N'Install'
BEGIN
    IF NOT EXISTS (SELECT 1 FROM msdb.dbo.sysoperators WHERE name = @OperatorName)
    BEGIN
        EXEC msdb.dbo.sp_add_operator @name = @OperatorName, @enabled = 1, @email_address = @OperatorEmail;
        SET @OpCreated = 1;
    END
    ELSE
        SELECT @OperatorNote = N'Operator ''' + @OperatorName + N''' already exists; left as it is (email '
            + ISNULL(NULLIF(email_address, N''), N'(none)') + CASE WHEN enabled = 0 THEN N', DISABLED' ELSE N'' END + N').'
        FROM msdb.dbo.sysoperators WHERE name = @OperatorName;

    SELECT @i = MIN(ID), @n = MAX(ID) FROM @Work;
    WHILE @i <= @n
    BEGIN
        SELECT @AlertName = AlertName, @Old1 = OldAppName, @Old2 = OldScriptPrefix, @Mark = OldScriptMark, @ThisDelay = Delay, @Msg = MessageId, @Sev = Severity, @AlertType = AlertType, @Logged = Logged, @Stem = Stem
        FROM @Work WHERE ID = @i AND Defined = 1;
        IF @@ROWCOUNT = 1
        BEGIN
            BEGIN TRY
                SET @AlertId = NULL;
                SET @Earlier = NULL;
                SET @EarlierOurs = 0;
                /* Ours only when it is in our category: an alert of the same name outside it is not ours and is left alone. */
                SELECT @AlertId = a.id FROM msdb.dbo.sysalerts AS a
                INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
                WHERE a.name = @AlertName AND c.name = @Category;
                /* Ours under other name settings or an older pack version's wording (always), or an earlier script's alert
                   (@AdoptEarlierAlerts = 1), on this very condition. */
                IF @AlertId IS NULL
                    SELECT TOP (1) @Earlier = a.name, @EarlierOurs = CASE WHEN c.name = @Category THEN 1 ELSE 0 END
                    FROM msdb.dbo.sysalerts AS a
                    LEFT JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
                    WHERE a.performance_condition IS NULL AND a.message_id = @Msg AND a.severity = @Sev
                      AND ISNULL(a.database_name, N'') = N'' AND ISNULL(a.event_description_keyword, N'') = N''
                      AND ((c.name = @Category AND (RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix) OR CHARINDEX(@Stem, a.name) > 0))
                           OR (@AdoptEarlierAlerts = 1 AND RIGHT(a.name, 13) <> @LegacySuffix AND NOT (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix)
                               AND (a.name = @Old1 OR (LEFT(a.name, DATALENGTH(@Old2) / 2) = @Old2 AND (@Mark = N'' OR CHARINDEX(@Mark, a.name) > 0)))))
                    ORDER BY CASE WHEN c.name = @Category THEN 0 ELSE 1 END, a.id;
                /* Our category, made the first time an alert goes into it. */
                IF NOT EXISTS (SELECT 1 FROM msdb.dbo.syscategories WHERE category_class = 2 AND name = @Category)
                   AND (@Earlier IS NOT NULL OR (@AlertId IS NULL AND NOT EXISTS (
                        SELECT 1 FROM msdb.dbo.sysalerts
                        WHERE performance_condition IS NULL AND message_id = @Msg AND severity = @Sev
                          AND ISNULL(database_name, N'') = N'' AND ISNULL(event_description_keyword, N'') = N'')))
                BEGIN
                    EXEC msdb.dbo.sp_add_category @class = N'ALERT', @type = N'NONE', @name = @Category;
                    SET @CatCreated = @CatCreated + 1;
                END
                /* An earlier alert of ours on this very condition: rename it and file it under our category. */
                IF @Earlier IS NOT NULL
                BEGIN
                    EXEC msdb.dbo.sp_update_alert @name = @Earlier, @new_name = @AlertName, @category_name = @Category,
                        @delay_between_responses = @ThisDelay;
                    IF @EarlierOurs = 1 SET @Renamed = @Renamed + 1; ELSE SET @Adopted = @Adopted + 1;
                    SELECT @AlertId = id FROM msdb.dbo.sysalerts WHERE name = @AlertName;
                END
                /* SQL Server refuses a second alert on one condition (Msg 14501). A server alert under another name already
                   covers it: leave it to that alert. */
                IF @AlertId IS NULL AND NOT EXISTS (
                    SELECT 1 FROM msdb.dbo.sysalerts
                    WHERE performance_condition IS NULL AND message_id = @Msg AND severity = @Sev
                      AND ISNULL(database_name, N'') = N'' AND ISNULL(event_description_keyword, N'') = N'')
                BEGIN
                    EXEC msdb.dbo.sp_add_alert @name = @AlertName, @message_id = @Msg, @severity = @Sev, @enabled = 1,
                        @delay_between_responses = @ThisDelay, @include_event_description_in = 1,
                        @notification_message = @AlertMessageOrNull, @category_name = @Category;
                    SET @Created = @Created + 1;
                    SELECT @AlertId = id FROM msdb.dbo.sysalerts WHERE name = @AlertName;
                END
                IF @AlertId IS NOT NULL
                BEGIN
                    /* Our alert with another throttle (an older pack version, or changed by hand): set its tier's. */
                    IF EXISTS (SELECT 1 FROM msdb.dbo.sysalerts AS a
                               INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
                               WHERE a.id = @AlertId AND c.name = @Category AND a.delay_between_responses <> @ThisDelay)
                    BEGIN
                        EXEC msdb.dbo.sp_update_alert @name = @AlertName, @delay_between_responses = @ThisDelay;
                        SET @Throttled = @Throttled + 1;
                    END
                    IF NOT EXISTS (SELECT 1 FROM msdb.dbo.sysnotifications AS sn
                                   INNER JOIN msdb.dbo.sysoperators AS so ON so.id = sn.operator_id
                                   WHERE sn.alert_id = @AlertId AND so.name = @OperatorName AND (sn.notification_method & 1) = 1)
                    BEGIN
                        IF EXISTS (SELECT 1 FROM msdb.dbo.sysnotifications AS sn
                                   INNER JOIN msdb.dbo.sysoperators AS so ON so.id = sn.operator_id
                                   WHERE sn.alert_id = @AlertId AND so.name = @OperatorName)
                            EXEC msdb.dbo.sp_update_notification @alert_name = @AlertName, @operator_name = @OperatorName, @notification_method = 1;
                        ELSE
                            EXEC msdb.dbo.sp_add_notification @alert_name = @AlertName, @operator_name = @OperatorName, @notification_method = 1;
                        SET @NotifAdded = @NotifAdded + 1;
                    END
                    IF @TurnOnErrorLogging = 1 AND @AlertType = N'Error' AND @Logged = 0
                    BEGIN
                        SET @Prop = @LogMark + CONVERT(NVARCHAR(10), @Msg);
                        EXEC master.sys.sp_altermessage @Msg, 'WITH_LOG', 'true';
                        IF NOT EXISTS (SELECT 1 FROM msdb.sys.extended_properties WHERE class = 0 AND name = @Prop)
                            EXEC msdb.sys.sp_addextendedproperty @name = @Prop, @value = N'Turned on by the SQLDBA.ORG Alert Pack; Remove turns it off.';
                        SET @LogOn = @LogOn + 1;
                    END
                END
            END TRY
            BEGIN CATCH
                INSERT INTO @Failures (AlertName, Step, Error) VALUES (@AlertName, N'Install', ERROR_MESSAGE());
            END CATCH;
        END
        SET @i = @i + 1;
    END

    /* Our alerts for conditions this pack version no longer lists, and the error logging Install turned on for them.
       An alert of ours on a condition the pack still lists is never retired: Install renamed it above. */
    DECLARE @Retire TABLE (RowID INT IDENTITY(1,1) PRIMARY KEY, AlertName sysname);
    INSERT INTO @Retire (AlertName)
    SELECT a.name FROM msdb.dbo.sysalerts AS a
    INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
    WHERE c.name = @Category AND (RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix))
      AND NOT EXISTS (SELECT 1 FROM @Work AS w WHERE w.AlertName = a.name COLLATE DATABASE_DEFAULT)
      AND NOT EXISTS (SELECT 1 FROM @Work AS w WHERE w.Defined = 1 AND w.MessageId = a.message_id AND w.Severity = a.severity)
    ORDER BY a.id;
    SELECT @i = MIN(RowID), @n = MAX(RowID) FROM @Retire;
    WHILE @i <= @n
    BEGIN
        SELECT @AlertName = AlertName FROM @Retire WHERE RowID = @i;
        BEGIN TRY
            EXEC msdb.dbo.sp_delete_alert @name = @AlertName;   -- deletes its notifications too
            SET @Retired = @Retired + 1;
        END TRY
        BEGIN CATCH
            INSERT INTO @Failures (AlertName, Step, Error) VALUES (@AlertName, N'Retire', ERROR_MESSAGE());
        END CATCH;
        SET @i = @i + 1;
    END
    DECLARE @StaleLogs TABLE (RowID INT IDENTITY(1,1) PRIMARY KEY, PropName sysname, MessageId INT);
    INSERT INTO @StaleLogs (PropName, MessageId)
    SELECT x.name, x.MessageId
    FROM (SELECT name, TRY_CONVERT(INT, SUBSTRING(name, DATALENGTH(@LogMark) / 2 + 1, 20)) AS MessageId
          FROM msdb.sys.extended_properties WHERE class = 0 AND name LIKE N'SQLDBA.ORG WITH[_]LOG %') AS x
    WHERE NOT EXISTS (SELECT 1 FROM @Work AS w WHERE w.AlertType = N'Error' AND w.MessageId = x.MessageId);
    SELECT @i = MIN(RowID), @n = MAX(RowID) FROM @StaleLogs;
    WHILE @i <= @n
    BEGIN
        SELECT @Prop = PropName, @Msg = MessageId FROM @StaleLogs WHERE RowID = @i;
        BEGIN TRY
            IF EXISTS (SELECT 1 FROM master.sys.messages WHERE message_id = @Msg AND language_id = 1033 AND is_event_logged = 1)
            BEGIN
                EXEC master.sys.sp_altermessage @Msg, 'WITH_LOG', 'false';
                SET @LogOff = @LogOff + 1;
            END
            EXEC msdb.sys.sp_dropextendedproperty @name = @Prop;
        END TRY
        BEGIN CATCH
            INSERT INTO @Failures (AlertName, Step, Error) VALUES (@Prop, N'Retire logging', ERROR_MESSAGE());
        END CATCH;
        SET @i = @i + 1;
    END
END

/* ================================ REMOVE ================================= */
IF @Action = N'Remove'
BEGIN
    DECLARE @Ours TABLE (RowID INT IDENTITY(1,1) PRIMARY KEY, AlertId INT, AlertName sysname);
    INSERT INTO @Ours (AlertId, AlertName)
    SELECT a.id, a.name
    FROM msdb.dbo.sysalerts AS a
    INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
    WHERE c.name = @Category
      AND (RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix)
           OR EXISTS (SELECT 1 FROM @Work AS w WHERE w.MessageId = a.message_id AND w.Severity = a.severity
                      AND CHARINDEX(w.Stem, a.name COLLATE DATABASE_DEFAULT) > 0))
    ORDER BY a.id;

    SELECT @i = MIN(RowID), @n = MAX(RowID) FROM @Ours;
    WHILE @i <= @n
    BEGIN
        SELECT @AlertId = AlertId, @AlertName = AlertName FROM @Ours WHERE RowID = @i;
        BEGIN TRY
            SET @NotifRemoved = @NotifRemoved + (SELECT COUNT(*) FROM msdb.dbo.sysnotifications WHERE alert_id = @AlertId);
            EXEC msdb.dbo.sp_delete_alert @name = @AlertName;   -- deletes its notifications too
            SET @Removed = @Removed + 1;
        END TRY
        BEGIN CATCH
            INSERT INTO @Failures (AlertName, Step, Error) VALUES (@AlertName, N'Remove', ERROR_MESSAGE());
        END CATCH;
        SET @i = @i + 1;
    END

    /* Put event logging back for every error Install turned it on for. */
    DECLARE @Logs TABLE (RowID INT IDENTITY(1,1) PRIMARY KEY, PropName sysname, MessageId INT);
    INSERT INTO @Logs (PropName, MessageId)
    SELECT name, TRY_CONVERT(INT, SUBSTRING(name, DATALENGTH(@LogMark) / 2 + 1, 20))
    FROM msdb.sys.extended_properties WHERE class = 0 AND name LIKE N'SQLDBA.ORG WITH[_]LOG %';
    SELECT @i = MIN(RowID), @n = MAX(RowID) FROM @Logs;
    WHILE @i <= @n
    BEGIN
        SELECT @Prop = PropName, @Msg = MessageId FROM @Logs WHERE RowID = @i;
        BEGIN TRY
            IF EXISTS (SELECT 1 FROM master.sys.messages WHERE message_id = @Msg AND language_id = 1033 AND is_event_logged = 1)
            BEGIN
                EXEC master.sys.sp_altermessage @Msg, 'WITH_LOG', 'false';
                SET @LogOff = @LogOff + 1;
            END
            EXEC msdb.sys.sp_dropextendedproperty @name = @Prop;
        END TRY
        BEGIN CATCH
            INSERT INTO @Failures (AlertName, Step, Error) VALUES (@Prop, N'Remove logging', ERROR_MESSAGE());
        END CATCH;
        SET @i = @i + 1;
    END

    IF EXISTS (SELECT 1 FROM msdb.dbo.syscategories WHERE category_class = 2 AND name = @Category)
       AND NOT EXISTS (SELECT 1 FROM msdb.dbo.sysalerts AS a INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id WHERE c.name = @Category AND c.category_class = 2)
    BEGIN
        EXEC msdb.dbo.sp_delete_category @class = N'ALERT', @name = @Category;
        SET @CatRemoved = @CatRemoved + 1;
    END

    IF @RemoveOperator = 1
    BEGIN
        DECLARE @OpId INT = (SELECT id FROM msdb.dbo.sysoperators WHERE name = @OperatorName);
        IF @OpId IS NULL
            SET @OperatorNote = N'Operator ''' + @OperatorName + N''' does not exist; nothing to remove.';
        ELSE IF EXISTS (SELECT 1 FROM msdb.dbo.sysnotifications WHERE operator_id = @OpId)
            SET @OperatorNote = N'Operator ''' + @OperatorName + N''' kept: other alerts still notify it.';
        ELSE IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE notify_email_operator_id = @OpId OR notify_page_operator_id = @OpId OR notify_netsend_operator_id = @OpId)
            SET @OperatorNote = N'Operator ''' + @OperatorName + N''' kept: SQL Agent jobs notify it.';
        ELSE IF @FailSafeOperator = @OperatorName
            SET @OperatorNote = N'Operator ''' + @OperatorName + N''' kept: it is the SQL Agent fail-safe operator.';
        ELSE
        BEGIN
            BEGIN TRY
                EXEC msdb.dbo.sp_delete_operator @name = @OperatorName;
                SET @OpRemoved = 1;
            END TRY
            BEGIN CATCH
                INSERT INTO @Failures (AlertName, Step, Error) VALUES (@OperatorName, N'Remove operator', ERROR_MESSAGE());
            END CATCH;
        END
    END
    ELSE
        SET @OperatorNote = N'Operator ''' + @OperatorName + N''' left in place (@RemoveOperator = 0).';
END

/* ---- State after the action, per condition. ---- */
DECLARE @AllOurs TABLE (AlertId INT PRIMARY KEY);
INSERT INTO @AllOurs (AlertId)
SELECT a.id FROM msdb.dbo.sysalerts AS a
INNER JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
WHERE c.name = @Category
  AND (RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix)
       OR EXISTS (SELECT 1 FROM @Work AS w WHERE w.MessageId = a.message_id AND w.Severity = a.severity
                  AND CHARINDEX(w.Stem, a.name COLLATE DATABASE_DEFAULT) > 0));

UPDATE w SET OurAlertId = a.id
FROM @Work AS w
INNER JOIN msdb.dbo.sysalerts AS a ON a.name = w.AlertName COLLATE DATABASE_DEFAULT
INNER JOIN @AllOurs AS o ON o.AlertId = a.id;
UPDATE w SET CoverAlertId = c.id, CoverAlertName = c.name
FROM @Work AS w
CROSS APPLY (SELECT TOP (1) a.id, a.name FROM msdb.dbo.sysalerts AS a
             WHERE a.performance_condition IS NULL AND a.message_id = w.MessageId AND a.severity = w.Severity
               AND ISNULL(a.database_name, N'') = N'' AND ISNULL(a.event_description_keyword, N'') = N''
             ORDER BY a.id) AS c
WHERE w.OurAlertId IS NULL;
UPDATE @Work SET EarlierAlertName = CoverAlertName
WHERE OurAlertId IS NULL AND (CoverAlertId IN (SELECT AlertId FROM @AllOurs) OR (RIGHT(CoverAlertName, 13) <> @LegacySuffix AND NOT (@SuffixLen > 0 AND RIGHT(CoverAlertName, @SuffixLen) = @NameSuffix)))
  AND (CoverAlertId IN (SELECT AlertId FROM @AllOurs) OR CoverAlertName = OldAppName COLLATE DATABASE_DEFAULT
       OR (LEFT(CoverAlertName, DATALENGTH(OldScriptPrefix) / 2) = OldScriptPrefix COLLATE DATABASE_DEFAULT
           AND (OldScriptMark = N'' OR CHARINDEX(OldScriptMark, CoverAlertName COLLATE DATABASE_DEFAULT) > 0)));
UPDATE w SET Logged = CONVERT(BIT, m.is_event_logged)
FROM @Work AS w INNER JOIN master.sys.messages AS m ON m.message_id = w.MessageId AND m.language_id = 1033
WHERE w.AlertType = N'Error';

DECLARE @Installed INT, @InstalledNoNotify INT, @Missing INT, @Covered INT, @EarlierCount INT, @NotDefined INT, @Foreign INT, @CheckByHand INT, @LogMarks INT;
SELECT @Installed    = SUM(CASE WHEN OurAlertId IS NOT NULL THEN 1 ELSE 0 END),
       @Missing      = SUM(CASE WHEN Defined = 1 AND OurAlertId IS NULL AND CoverAlertId IS NULL THEN 1 ELSE 0 END),
       @EarlierCount = SUM(CASE WHEN Defined = 1 AND OurAlertId IS NULL AND EarlierAlertName IS NOT NULL THEN 1 ELSE 0 END),
       @Covered      = SUM(CASE WHEN Defined = 1 AND OurAlertId IS NULL AND CoverAlertId IS NOT NULL AND EarlierAlertName IS NULL THEN 1 ELSE 0 END),
       @NotDefined   = SUM(CASE WHEN Defined = 0 THEN 1 ELSE 0 END)
FROM @Work;
SELECT @InstalledNoNotify = COUNT(*) FROM @Work AS w
WHERE w.OurAlertId IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM msdb.dbo.sysnotifications AS sn INNER JOIN msdb.dbo.sysoperators AS so ON so.id = sn.operator_id
    WHERE sn.alert_id = w.OurAlertId AND so.name = @OperatorName AND (sn.notification_method & 1) = 1);
SELECT @Foreign = COUNT(*) FROM msdb.dbo.sysalerts AS a WHERE NOT EXISTS (SELECT 1 FROM @AllOurs AS o WHERE o.AlertId = a.id);
SELECT @CheckByHand = COUNT(*) FROM msdb.dbo.sysalerts AS a
LEFT JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
WHERE NOT EXISTS (SELECT 1 FROM @AllOurs AS o WHERE o.AlertId = a.id)
  AND (RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix) OR c.name = @Category);
SELECT @LogMarks = COUNT(*) FROM msdb.sys.extended_properties WHERE class = 0 AND name LIKE N'SQLDBA.ORG WITH[_]LOG %';

DECLARE @Changes INT = @Created + @Adopted + @Renamed + @Throttled + @Retired + @NotifAdded + @LogOn + @OpCreated + @CatCreated + @Removed + @LogOff + @OpRemoved + @CatRemoved;
DECLARE @FailCount INT = (SELECT COUNT(*) FROM @Failures);

INSERT INTO @Summary (Item, Value) VALUES
 (N'Server', @Server),
 (N'Action', @Action),
 (N'Result', CASE WHEN @FailCount > 0 THEN N'Finished with ' + CONVERT(NVARCHAR(10), @FailCount) + N' failure(s): see the failures list'
                  WHEN @Action = N'Report' THEN N'Report only: nothing was changed'
                  WHEN @Changes = 0 THEN N'Nothing to change: the server was already in the state asked for'
                  ELSE N'Done' END),
 (N'SQL Server Agent', ISNULL(@AgentState, N'unknown')),
 (N'Agent mail profile', CASE WHEN @Edition = 8 THEN N'(Managed Instance: check the Agent mail profile in SSMS)'
                              WHEN @UseDbMail = 1 AND ISNULL(@MailProfile, N'') <> N'' THEN @MailProfile
                              ELSE N'NONE: alerts fire but send no email until SQL Agent has a Database Mail profile' END),
 (N'Operator', @OperatorName + CASE WHEN EXISTS (SELECT 1 FROM msdb.dbo.sysoperators WHERE name = @OperatorName)
                                    THEN N' (exists, email ' + ISNULL((SELECT NULLIF(email_address, N'') FROM msdb.dbo.sysoperators WHERE name = @OperatorName), N'(none)') + N')'
                                    ELSE N' (does not exist)' END),
 (N'Alert names', @NamePrefix + N'<alert text>' + @NameSuffix),
 (N'Pack conditions', CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM @Work))),
 (N'  Page tier (one email per alert per ' + CONVERT(NVARCHAR(10), @PageDelay / 60) + N' min at most)', CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM @Work WHERE Tier = N'Page'))),
 (N'  Digest tier (one email per alert per ' + CONVERT(NVARCHAR(10), @DigestDelay / 60) + N' min at most)', CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM @Work WHERE Tier = N'Digest'))),
 (N'Installed (ours)', CONVERT(NVARCHAR(10), @Installed)),
 (N'  of which not emailing the operator', CONVERT(NVARCHAR(10), @InstalledNoNotify)),
 (N'Missing', CONVERT(NVARCHAR(10), @Missing)),
 (N'Earlier SQLDBA.ORG or SQLTriage alerts (Install adopts them)', CONVERT(NVARCHAR(10), @EarlierCount)),
 (N'Covered by a server alert that is not ours', CONVERT(NVARCHAR(10), @Covered)),
 (N'Not defined on this SQL Server version', CONVERT(NVARCHAR(10), @NotDefined)),
 (N'Alerts on the server that are not ours', CONVERT(NVARCHAR(10), @Foreign)),
 (N'  of which look like ours (check by hand)', CONVERT(NVARCHAR(10), @CheckByHand)),
 (N'Errors we set to log (WITH_LOG marks)', CONVERT(NVARCHAR(10), @LogMarks));
IF @Action = N'Install'
    INSERT INTO @Summary (Item, Value) VALUES
     (N'Alerts created', CONVERT(NVARCHAR(10), @Created)),
     (N'Earlier alerts adopted (renamed)', CONVERT(NVARCHAR(10), @Adopted)),
     (N'Our alerts renamed (name settings or wording)', CONVERT(NVARCHAR(10), @Renamed)),
     (N'Throttle set to the tier''s', CONVERT(NVARCHAR(10), @Throttled)),
     (N'Alerts retired (no longer in the pack)', CONVERT(NVARCHAR(10), @Retired)),
     (N'Errors set back to not log (retired)', CONVERT(NVARCHAR(10), @LogOff)),
     (N'Notifications added', CONVERT(NVARCHAR(10), @NotifAdded)),
     (N'Errors set to log (WITH_LOG)', CONVERT(NVARCHAR(10), @LogOn)),
     (N'Operator created', CONVERT(NVARCHAR(10), @OpCreated)),
     (N'Categories created', CONVERT(NVARCHAR(10), @CatCreated));
IF @Action = N'Remove'
    INSERT INTO @Summary (Item, Value) VALUES
     (N'Alerts removed', CONVERT(NVARCHAR(10), @Removed)),
     (N'Notifications removed', CONVERT(NVARCHAR(10), @NotifRemoved)),
     (N'Errors set back to not log', CONVERT(NVARCHAR(10), @LogOff)),
     (N'Categories removed', CONVERT(NVARCHAR(10), @CatRemoved)),
     (N'Operator removed', CONVERT(NVARCHAR(10), @OpRemoved));
IF @OperatorNote IS NOT NULL INSERT INTO @Summary (Item, Value) VALUES (N'Operator note', @OperatorNote);
IF @Note IS NOT NULL INSERT INTO @Summary (Item, Value) VALUES (N'Note', @Note);
INSERT INTO @Summary (Item, Value) VALUES (N'Changes made', CONVERT(NVARCHAR(10), @Changes));

SELECT Item, Value FROM @Summary ORDER BY Seq;

IF @FailCount > 0
    SELECT AlertName, Step, Error FROM @Failures;

IF @Action = N'Report'
BEGIN
    SELECT w.AlertType + N' ' + CONVERT(NVARCHAR(10), w.TheNumber) AS Condition,
           w.Tier,
           w.AlertName AS OurAlert,
           CASE WHEN w.Defined = 0 THEN N'Not defined on this SQL Server version'
                WHEN w.OurAlertId IS NOT NULL AND EXISTS (
                    SELECT 1 FROM msdb.dbo.sysnotifications AS sn INNER JOIN msdb.dbo.sysoperators AS so ON so.id = sn.operator_id
                    WHERE sn.alert_id = w.OurAlertId AND so.name = @OperatorName AND (sn.notification_method & 1) = 1) THEN N'Installed'
                WHEN w.OurAlertId IS NOT NULL THEN N'Installed, does not email the operator'
                WHEN w.EarlierAlertName IS NOT NULL THEN N'Earlier SQLDBA.ORG or SQLTriage alert: Install adopts it'
                WHEN w.CoverAlertId IS NOT NULL THEN N'Covered by a server alert that is not ours'
                ELSE N'Missing' END AS Status,
           w.CoverAlertName AS CoveringAlert,
           CASE WHEN w.AlertType = N'Severity' THEN N'n/a (severity)'
                WHEN w.Logged = 1 THEN N'Yes' WHEN w.Logged = 0 THEN N'No' ELSE N'n/a' END AS ErrorLogged
    FROM @Work AS w ORDER BY w.ID;

    SELECT a.name AS ServerAlert,
           CASE WHEN o.AlertId IS NOT NULL THEN N'Ours, not under this pack''s name: Install renames it, or retires it when the pack no longer lists it'
                WHEN RIGHT(a.name, 13) = @LegacySuffix OR (@SuffixLen > 0 AND RIGHT(a.name, @SuffixLen) = @NameSuffix) OR c.name = @Category THEN N'Looks like ours, but name and category do not both match: check by hand'
                ELSE N'Not ours (left alone)' END AS Owner,
           CASE WHEN a.performance_condition IS NOT NULL THEN N'Performance: ' + a.performance_condition
                WHEN a.message_id <> 0 THEN N'Error ' + CONVERT(NVARCHAR(10), a.message_id)
                ELSE N'Severity ' + CONVERT(NVARCHAR(10), a.severity) END AS Condition,
           CASE WHEN a.enabled = 1 THEN N'Yes' ELSE N'No' END AS Enabled,
           ISNULL(STUFF((SELECT N', ' + so.name FROM msdb.dbo.sysnotifications AS sn
                         INNER JOIN msdb.dbo.sysoperators AS so ON so.id = sn.operator_id
                         WHERE sn.alert_id = a.id ORDER BY so.name
                         FOR XML PATH(N''), TYPE).value(N'.', N'NVARCHAR(MAX)'), 1, 2, N''), N'(nobody)') AS Notifies
    FROM msdb.dbo.sysalerts AS a
    LEFT JOIN @AllOurs AS o ON o.AlertId = a.id
    LEFT JOIN msdb.dbo.syscategories AS c ON c.category_id = a.category_id AND c.category_class = 2
    WHERE o.AlertId IS NULL OR NOT EXISTS (SELECT 1 FROM @Work AS w WHERE w.AlertName = a.name COLLATE DATABASE_DEFAULT)
    ORDER BY a.name;
END
