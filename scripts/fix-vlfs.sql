/*
=====================================================================================================
 fix-vlfs.sql  -  shrink and regrow transaction logs that have too many VLFs
 SQLDBA.ORG    https://github.com/SQLDBA-ORG/sqldba
=====================================================================================================
 WHAT IT DOES, for each user database whose log has @VLFThreshold or more VLFs:
   1. Counts the VLFs (sys.dm_db_log_info, or DBCC LOGINFO before SQL 2016 SP2) and records the
      log's size and growth setting.
   2. Takes @InitialLogBackups (default 3) log backups into the same folder as the last LOG backup
      in msdb. It skips the database, and says why, when:
        - that last log backup went to a third-party tool: a virtual device or a GUID-style device
          name (Veeam, Commvault, NetBackup, Azure Backup and the like), or to URL, tape or NUL;
        - there is no log backup, or the log chain has not started;
        - the database is in SIMPLE recovery;
        - it is a log shipping primary, an availability group secondary, or has more than one log file.
   3. Shrinks the log with DBCC SHRINKFILE, with a log backup between passes, until the VLF count
      stops falling, reaches @ShrinkDoneVLFs, or hits @MaxShrinkPasses. When it stalls it prints
      log_reuse_wait_desc and the oldest open transaction.
   4. Grows the log back to its old size (or @TargetLogSizeMB) in chunks picked by @ChunkMode.
   5. Sets a fixed MB autogrowth on the log (@AutoGrowthMB; by default 512 MB for logs over 10 GB,
      256 MB for 1 to 10 GB, 128 MB under 1 GB).

 @WhatIf = 1 (the default) prints every command and changes nothing. Set @WhatIf = 0 to run it.
 Read the Messages tab. Each shrink pass also returns DBCC SHRINKFILE's own one-row result set;
 the summary and the list of log backups taken are the last two result sets.

 RUN IT ON  SQL Server 2008 R2 and later. In an availability group, run it on the primary replica;
            secondaries are skipped. On Azure SQL Managed Instance it takes no log backups of its
            own: it waits @MIWaitSeconds between shrink passes for the automatic log backups.
 NEEDS      sysadmin.

 RUN IT IN A QUIET WINDOW. After the shrink the log is very small, so sessions that write must wait
            while it grows back, and each growth is zero-filled first (up to 8000 MB at a time).
            Do not run it while a full or differential backup of the database is running: the shrink
            or the growth can fail, and the log is then left small.

 THE LOG BACKUPS IT TAKES ARE PART OF YOUR LOG CHAIN. Keep them with your other log backups.
 The script lists them at the end.

 WHY NOT PERCENT GROWTH: a percentage gives a different growth size every time, so VLF sizes and
 counts drift, and a big log then grows (and zero-fills) in long stalls. Use a fixed MB growth.

 VLF RULES (for each log growth)
   SQL 2014+             growth smaller than 1/8 of the current log size -> 1 VLF
   SQL 2022+ and Azure   growth of 64 MB or less                          -> 1 VLF
   otherwise             under 64 MB -> 4 VLFs, 64 MB to 1 GB -> 8 VLFs, over 1 GB -> 16 VLFs
=====================================================================================================
*/
SET NOCOUNT ON;

/* =============================================== PARAMETERS =============================================== */
DECLARE @VLFThreshold      int          = 500;     /* fix logs with at least this many VLFs */
DECLARE @DatabaseName      sysname      = NULL;    /* one database; NULL = every user database over the threshold */
DECLARE @WhatIf            bit          = 1;       /* 1 = print the plan and the commands only; 0 = do it */
DECLARE @ChunkMode         varchar(20)  = 'VERSION_AWARE'; /* grow-back chunks, see below */
DECLARE @TargetLogSizeMB   int          = NULL;    /* grow back to this size; NULL = the size the log had before */
DECLARE @AutoGrowthMB      int          = NULL;    /* fixed autogrowth set on the log at the end; NULL = by log size:
                                                      over 10 GB 512 MB, 1 to 10 GB 256 MB, under 1 GB 128 MB */
DECLARE @AutoGrowthPercent int          = NULL;    /* NOT recommended. Set only if you insist; it overrides @AutoGrowthMB */
DECLARE @InitialLogBackups int          = 3;       /* log backups before the first shrink */
DECLARE @MaxShrinkPasses   int          = 10;      /* most shrink passes, with a log backup between each */
DECLARE @StallPasses       int          = 2;       /* stop after this many passes in a row with no fall in VLFs */
DECLARE @ShrinkDoneVLFs    int          = 8;       /* stop shrinking once the log is down to this many VLFs */
DECLARE @PassDelaySeconds  int          = 5;       /* pause between passes (lets AG secondaries harden the log) */
DECLARE @MIWaitSeconds     int          = 300;     /* Managed Instance: wait for the automatic log backups between passes */
/*
 @ChunkMode  (how the log is grown back)
   VERSION_AWARE  SQL 2014+: one growth up to 8000 MB (16 VLFs of up to 500 MB), then growths just under
                  1/8 of the current size, so each adds 1 VLF (capped at 8000 MB). Fewest VLFs.
                  Before SQL 2014 it is the same as FIXED_8000.
   FIXED_8000     growths of 8000 MB: 16 VLFs of 500 MB each, on every version.
                  (8000, not 8192: growths in exact multiples of 4 GB hit an old bug.)
   FIXED_4000     growths of 4000 MB: 16 VLFs of 250 MB. Twice the VLFs, finer log truncation.
   SCALED         one growth if the target is 8000 MB or less, else 8 equal growths: about 128 equal VLFs.
*/
/* ========================================================================================================== */

DECLARE @Major int = CONVERT(int, PARSENAME(CONVERT(varchar(32), SERVERPROPERTY('ProductVersion')), 4));
DECLARE @Engine int = CONVERT(int, SERVERPROPERTY('EngineEdition'));
DECLARE @IsMI bit = CASE WHEN @Engine = 8 THEN 1 ELSE 0 END;
DECLARE @Rule1of8 bit = CASE WHEN @Major >= 12 OR @Engine = 8 THEN 1 ELSE 0 END;
DECLARE @Rule64MB bit = CASE WHEN @Major >= 16 OR @Engine = 8 THEN 1 ELSE 0 END;
DECLARE @GuidPattern nvarchar(400) = N'%' + REPLICATE(N'[0-9A-Fa-f]', 8) + N'-' + REPLICATE(N'[0-9A-Fa-f]', 4) + N'-'
      + REPLICATE(N'[0-9A-Fa-f]', 4) + N'-' + REPLICATE(N'[0-9A-Fa-f]', 4) + N'-' + REPLICATE(N'[0-9A-Fa-f]', 12) + N'%';
DECLARE @msg nvarchar(2000), @cmd nvarchar(max), @CountSql nvarchar(max), @delay char(8), @miDelay char(8);

IF @Engine = 5
BEGIN RAISERROR(N'Azure SQL Database manages its own log; this script is not for it.', 16, 1); RETURN; END;
IF @ChunkMode NOT IN ('VERSION_AWARE', 'FIXED_8000', 'FIXED_4000', 'SCALED')
BEGIN RAISERROR(N'@ChunkMode must be VERSION_AWARE, FIXED_8000, FIXED_4000 or SCALED.', 16, 1); RETURN; END;
IF @VLFThreshold < 1 OR @MaxShrinkPasses < 1 OR @InitialLogBackups < 0 OR @StallPasses < 1
   OR @AutoGrowthMB < 1 OR @AutoGrowthPercent < 1
BEGIN RAISERROR(N'Check the parameters: thresholds, passes and growth must be positive.', 16, 1); RETURN; END;

SET @delay   = CONVERT(char(8), DATEADD(second, @PassDelaySeconds, 0), 108);
SET @miDelay = CONVERT(char(8), DATEADD(second, @MIWaitSeconds, 0), 108);

SET @msg = N'fix-vlfs on ' + @@SERVERNAME + N' (SQL major version ' + CAST(@Major AS nvarchar(5))
         + N', engine edition ' + CAST(@Engine AS nvarchar(5)) + N') at ' + CONVERT(nvarchar(19), GETDATE(), 120) + N'. '
         + CASE WHEN @WhatIf = 1 THEN N'WHATIF: printing the commands only, nothing is changed.' ELSE N'LIVE RUN.' END;
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
IF IS_SRVROLEMEMBER('sysadmin') = 0
    RAISERROR(N'WARNING: you are not sysadmin; backups, shrinks and file changes will fail.', 0, 1) WITH NOWAIT;
IF @WhatIf = 0
    RAISERROR(N'WARNING: writes in each database can stall while its log grows back. Run this in a quiet window, and not during a full or differential backup.', 0, 1) WITH NOWAIT;
IF @AutoGrowthPercent IS NOT NULL
    RAISERROR(N'WARNING: percent autogrowth asked for. A fixed MB growth gives even VLFs; percent does not.', 0, 1) WITH NOWAIT;

/* VLF count for one log file: sys.dm_db_log_info (2016 SP2+), else DBCC LOGINFO */
IF OBJECT_ID('sys.dm_db_log_info') IS NOT NULL
    SET @CountSql = N'SELECT @n = COUNT(*), @act = ISNULL(SUM(CASE WHEN vlf_active = 1 THEN 1 ELSE 0 END), 0)
FROM sys.dm_db_log_info(@dbid) WHERE file_id = @fid;';
ELSE
    SET @CountSql = N'DECLARE @li TABLE (' + CASE WHEN @Major >= 11 THEN N'RecoveryUnitId int, ' ELSE N'' END
      + N'FileId int, FileSize numeric(20,0), StartOffset numeric(20,0), FSeqNo numeric(20,0), Status int, Parity int, CreateLSN numeric(25,0));
DECLARE @c nvarchar(100);
SET @c = N''DBCC LOGINFO('' + CONVERT(nvarchar(10), @dbid) + N'') WITH NO_INFOMSGS'';
INSERT @li EXEC (@c);
SELECT @n = COUNT(*), @act = ISNULL(SUM(CASE WHEN Status = 2 THEN 1 ELSE 0 END), 0) FROM @li WHERE FileId = @fid;';

IF OBJECT_ID('tempdb..#fv_db') IS NOT NULL DROP TABLE #fv_db;
IF OBJECT_ID('tempdb..#fv_result') IS NOT NULL DROP TABLE #fv_result;
IF OBJECT_ID('tempdb..#fv_files') IS NOT NULL DROP TABLE #fv_files;

CREATE TABLE #fv_db (database_id int NOT NULL PRIMARY KEY, name sysname NOT NULL, recovery nvarchar(60) NULL,
    log_files int NULL, fid int NULL, log_name sysname NULL, size_mb bigint NULL, growth int NULL, is_percent bit NULL,
    max_size int NULL, vlfs int NULL, active_vlfs int NULL, read_error nvarchar(2000) NULL);
CREATE TABLE #fv_result (database_name sysname NOT NULL, vlfs_before int NULL, log_mb_before bigint NULL, growth_before varchar(30) NULL,
    vlfs_after_shrink int NULL, log_mb_after_shrink bigint NULL, vlfs_after int NULL, log_mb_after bigint NULL,
    predicted_vlfs int NULL, growth_after varchar(30) NULL, outcome nvarchar(2000) NULL);
CREATE TABLE #fv_files (database_name sysname NOT NULL, backup_file nvarchar(1000) NOT NULL, taken_at datetime NOT NULL);

INSERT #fv_db (database_id, name, recovery)
SELECT d.database_id, d.name, d.recovery_model_desc
FROM sys.databases AS d
WHERE d.database_id > 4 AND d.state = 0 AND d.is_read_only = 0 AND d.source_database_id IS NULL
  AND (@DatabaseName IS NULL OR d.name = @DatabaseName);

IF NOT EXISTS (SELECT 1 FROM #fv_db)
BEGIN
    SET @msg = CASE WHEN @DatabaseName IS NULL THEN N'No online, writable user databases found.'
                    ELSE N'Database ' + QUOTENAME(@DatabaseName) + N' not found, or it is offline, read-only, a system database or a snapshot.' END;
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    RETURN;
END;

UPDATE x SET log_files = f.n, fid = f.fid
FROM #fv_db AS x
JOIN (SELECT database_id, COUNT(*) AS n, MIN(file_id) AS fid FROM sys.master_files WHERE type = 1 GROUP BY database_id) AS f
  ON f.database_id = x.database_id;

UPDATE x SET log_name = mf.name, size_mb = CONVERT(bigint, mf.size) * 8 / 1024, growth = mf.growth,
             is_percent = mf.is_percent_growth, max_size = mf.max_size
FROM #fv_db AS x JOIN sys.master_files AS mf ON mf.database_id = x.database_id AND mf.file_id = x.fid;

DECLARE @dbid int, @fid int, @n int, @act int;
DECLARE fv_count CURSOR LOCAL FAST_FORWARD FOR SELECT database_id, fid FROM #fv_db WHERE fid IS NOT NULL;
OPEN fv_count;
FETCH NEXT FROM fv_count INTO @dbid, @fid;
WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        SET @n = NULL; SET @act = NULL;
        EXEC sp_executesql @CountSql, N'@dbid int, @fid int, @n int OUTPUT, @act int OUTPUT', @dbid, @fid, @n OUTPUT, @act OUTPUT;
        UPDATE #fv_db SET vlfs = @n, active_vlfs = @act WHERE database_id = @dbid;
    END TRY
    BEGIN CATCH
        UPDATE #fv_db SET read_error = ERROR_MESSAGE() WHERE database_id = @dbid;
    END CATCH;
    FETCH NEXT FROM fv_count INTO @dbid, @fid;
END;
CLOSE fv_count; DEALLOCATE fv_count;

SET @msg = N'VLF threshold ' + CAST(@VLFThreshold AS nvarchar(10)) + N'. Logs checked: ' + CAST((SELECT COUNT(*) FROM #fv_db) AS nvarchar(10))
         + N', at or over the threshold: ' + CAST((SELECT COUNT(*) FROM #fv_db WHERE vlfs >= @VLFThreshold) AS nvarchar(10)) + N'.';
RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;

DECLARE @r_name sysname, @r_err nvarchar(2000);
DECLARE fv_err CURSOR LOCAL FAST_FORWARD FOR SELECT name, read_error FROM #fv_db WHERE read_error IS NOT NULL;
OPEN fv_err; FETCH NEXT FROM fv_err INTO @r_name, @r_err;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @msg = N'  could not count VLFs in ' + QUOTENAME(@r_name) + N': ' + @r_err;
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    FETCH NEXT FROM fv_err INTO @r_name, @r_err;
END;
CLOSE fv_err; DEALLOCATE fv_err;

/* per-database working variables */
DECLARE @db sysname, @recovery nvarchar(60), @logFiles int, @logName sysname, @sizeMB bigint, @growth int, @isPct bit,
        @maxSize int, @vlfBefore int, @actBefore int, @growthDesc varchar(30), @skip nvarchar(1000), @role int,
        @familyGuid uniqueidentifier, @lastDev nvarchar(1000), @devType int, @lastAt datetime, @bsid int, @compress bit,
        @sepPos int, @dir nvarchar(1000), @sep nchar(1), @thumb varbinary(64), @encType nvarchar(64), @alg nvarchar(64),
        @encName sysname, @encClause nvarchar(400), @safeDb nvarchar(256), @file nvarchar(1000), @seq int, @stamp varchar(20),
        @target bigint, @cur bigint, @next bigint, @chunk bigint, @g bigint, @pv int, @pred int, @steps int, @free bigint,
        @pass int, @stall int, @prev int, @nb int, @err nvarchar(2000), @stop nvarchar(400), @shrunk bit,
        @vlfShrink int, @mbShrink bigint, @vlfAfter int, @mbAfter bigint, @growthAfter varchar(30), @reuse nvarchar(120),
        @oldTran nvarchar(400), @outcome nvarchar(2000), @agMB int, @chainLsn numeric(25,0), @lastLsn numeric(25,0);
DECLARE @fe TABLE (file_exists int, is_dir int, parent_exists int);

DECLARE fv_db CURSOR LOCAL FAST_FORWARD FOR
    SELECT database_id FROM #fv_db WHERE vlfs >= @VLFThreshold ORDER BY vlfs DESC;
OPEN fv_db;
FETCH NEXT FROM fv_db INTO @dbid;
WHILE @@FETCH_STATUS = 0
BEGIN
    SELECT @db = name, @recovery = recovery, @logFiles = log_files, @fid = fid, @logName = log_name, @sizeMB = size_mb,
           @growth = growth, @isPct = is_percent, @maxSize = max_size, @vlfBefore = vlfs, @actBefore = active_vlfs
    FROM #fv_db WHERE database_id = @dbid;

    SET @growthDesc = CASE WHEN @isPct = 1 THEN CAST(@growth AS varchar(10)) + '%'
                           WHEN @growth = 0 THEN 'none'
                           WHEN @growth < 128 THEN CAST(@growth * 8 AS varchar(10)) + ' KB'
                           ELSE CAST(@growth / 128 AS varchar(10)) + ' MB' END;
    SELECT @skip = NULL, @err = NULL, @stop = NULL, @shrunk = 0, @lastDev = NULL, @devType = NULL, @lastAt = NULL,
           @bsid = NULL, @compress = 0, @dir = NULL, @sep = N'\', @encClause = N'', @seq = 0,
           @vlfShrink = NULL, @mbShrink = NULL, @vlfAfter = NULL, @mbAfter = NULL, @pred = NULL, @growthAfter = NULL;

    SET @msg = N'';
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    SET @msg = N'==== ' + QUOTENAME(@db) + N': ' + CAST(@vlfBefore AS nvarchar(10)) + N' VLFs (' + CAST(@actBefore AS nvarchar(10))
             + N' active), log ' + QUOTENAME(@logName) + N' is ' + CAST(@sizeMB AS nvarchar(20)) + N' MB, growth '
             + @growthDesc + N', recovery ' + @recovery + N'.';
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;

    /* ---------- can we work on it? ---------- */
    IF @logFiles > 1
        SET @skip = N'it has ' + CAST(@logFiles AS nvarchar(5)) + N' log files; fix it by hand.';

    IF @skip IS NULL AND @IsMI = 0 AND @recovery = N'SIMPLE'
        SET @skip = N'SIMPLE recovery: there are no log backups to work with.';

    IF @skip IS NULL AND @Major >= 11
    BEGIN
        SET @role = NULL;
        BEGIN TRY
            EXEC sp_executesql N'SELECT @role = ars.role FROM sys.databases AS d
JOIN sys.dm_hadr_availability_replica_states AS ars ON ars.replica_id = d.replica_id WHERE d.database_id = @dbid;',
                N'@dbid int, @role int OUTPUT', @dbid, @role OUTPUT;
        END TRY
        BEGIN CATCH SET @role = NULL; END CATCH;
        IF @role IS NOT NULL AND @role <> 1
            SET @skip = N'it is an availability group secondary on this instance; run the script on the primary.';
        ELSE IF @role = 1
            RAISERROR(N'  It is an availability group primary: the shrink and the growth go to the secondaries too.', 0, 1) WITH NOWAIT;
    END;

    IF @skip IS NULL AND @IsMI = 0 AND OBJECT_ID(N'msdb.dbo.log_shipping_primary_databases') IS NOT NULL
    BEGIN
        IF EXISTS (SELECT 1 FROM msdb.dbo.log_shipping_primary_databases WHERE primary_database = @db)
            SET @skip = N'it is a log shipping primary: extra log backups here would break the log shipping restores.';
    END;

    IF @skip IS NULL AND @IsMI = 0
       AND EXISTS (SELECT 1 FROM sys.database_recovery_status WHERE database_id = @dbid AND last_log_backup_lsn IS NULL)
        SET @skip = N'its log chain has not started (no full backup since it went to FULL recovery), so BACKUP LOG would fail.';

    /* ---------- the last log backup decides where ours go ---------- */
    IF @skip IS NULL AND @IsMI = 0
    BEGIN
        SELECT @familyGuid = family_guid, @chainLsn = last_log_backup_lsn FROM sys.database_recovery_status WHERE database_id = @dbid;
        SELECT TOP (1) @lastDev = mf.physical_device_name, @devType = mf.device_type, @lastAt = bs.backup_finish_date,
               @bsid = bs.backup_set_id, @lastLsn = bs.last_lsn,
               @compress = CASE WHEN bs.compressed_backup_size < bs.backup_size THEN 1 ELSE 0 END
        FROM msdb.dbo.backupset AS bs
        JOIN msdb.dbo.backupmediafamily AS mf ON mf.media_set_id = bs.media_set_id
        WHERE bs.database_name = @db AND bs.type = 'L' AND bs.is_copy_only = 0 AND bs.family_guid = @familyGuid AND ISNULL(mf.mirror, 0) = 0
        ORDER BY bs.backup_finish_date DESC, bs.backup_set_id DESC, mf.family_sequence_number;

        IF @lastDev IS NULL
            SET @skip = N'no log backup for it in msdb on this instance.';
        ELSE IF @chainLsn <> @lastLsn
            SET @skip = N'the newest log backup of its chain is not in msdb on this instance (taken on another replica, msdb history deleted, or the chain was restarted). Find out what takes its log backups first.';
        ELSE
        BEGIN
            SET @msg = N'  Last log backup: ' + CONVERT(nvarchar(19), @lastAt, 120) + N' ('
                     + CAST(DATEDIFF(minute, @lastAt, GETDATE()) AS nvarchar(10)) + N' minutes ago), device type '
                     + CAST(@devType AS nvarchar(5)) + N': ' + @lastDev;
            RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
            IF @devType = 7 OR @lastDev LIKE @GuidPattern
                SET @skip = N'its last log backup went to a third-party tool (virtual device or GUID device name: Veeam, Commvault, NetBackup and the like). Native log backups here would split that tool''s log chain. Fix this one through that tool.';
            ELSE IF @devType = 9 OR @lastDev LIKE N'http%'
                SET @skip = N'its last log backup went to URL; this script only writes to disk.';
            ELSE IF UPPER(@lastDev) IN (N'NUL', N'NUL:', N'\\.\NUL') OR UPPER(@lastDev) LIKE N'%[\/]NUL'
                SET @skip = N'its last log backup went to NUL, so the log chain is already broken. Take a full backup first.';
            ELSE IF @devType NOT IN (2, 102)
                SET @skip = N'its last log backup went to a non-disk device (type ' + CAST(@devType AS nvarchar(5)) + N').';
            ELSE
            BEGIN
                SET @sepPos = PATINDEX(N'%[\/]%', REVERSE(@lastDev));
                IF @sepPos = 0
                    SET @skip = N'cannot work out a folder from ' + @lastDev;
                ELSE
                BEGIN
                    SET @dir = LEFT(@lastDev, LEN(@lastDev) - @sepPos);
                    SET @sep = SUBSTRING(@lastDev, LEN(@lastDev) - @sepPos + 1, 1);
                END;
            END;
        END;
    END;

    /* same encryption as the last log backup (SQL 2014+) */
    IF @skip IS NULL AND @IsMI = 0 AND @Major >= 12
    BEGIN
        SELECT @thumb = NULL, @encType = NULL, @alg = NULL, @encName = NULL;
        EXEC sp_executesql N'SELECT @thumb = encryptor_thumbprint, @encType = encryptor_type, @alg = key_algorithm
FROM msdb.dbo.backupset WHERE backup_set_id = @bsid;',
            N'@bsid int, @thumb varbinary(64) OUTPUT, @encType nvarchar(64) OUTPUT, @alg nvarchar(64) OUTPUT',
            @bsid, @thumb OUTPUT, @encType OUTPUT, @alg OUTPUT;
        IF @thumb IS NOT NULL
        BEGIN
            IF UPPER(@encType) LIKE N'CERT%'
                SELECT @encName = name FROM master.sys.certificates WHERE thumbprint = @thumb;
            ELSE
                SELECT @encName = name FROM master.sys.asymmetric_keys WHERE thumbprint = @thumb;
            IF @encName IS NULL
                SET @skip = N'its last log backup was encrypted and that certificate or key is not in master here.';
            ELSE
                SET @encClause = N', ENCRYPTION (ALGORITHM = ' + UPPER(@alg) + N', '
                               + CASE WHEN UPPER(@encType) LIKE N'CERT%' THEN N'SERVER CERTIFICATE' ELSE N'SERVER ASYMMETRIC KEY' END
                               + N' = ' + QUOTENAME(@encName) + N')';
        END;
    END;

    /* can the service account see the folder? */
    IF @skip IS NULL AND @IsMI = 0
    BEGIN
        BEGIN TRY
            DELETE @fe;
            INSERT @fe EXEC master.dbo.xp_fileexist @dir;
            IF EXISTS (SELECT 1 FROM @fe WHERE is_dir = 0)
                SET @skip = N'the SQL Server service cannot see the backup folder ' + @dir;
        END TRY
        BEGIN CATCH
            RAISERROR(N'  (could not check the backup folder with xp_fileexist; BACKUP will report any problem)', 0, 1) WITH NOWAIT;
        END CATCH;
    END;

    IF @skip IS NOT NULL
    BEGIN
        SET @msg = N'  SKIPPED: ' + @skip;
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
        INSERT #fv_result (database_name, vlfs_before, log_mb_before, growth_before, outcome)
        VALUES (@db, @vlfBefore, @sizeMB, @growthDesc, N'SKIPPED: ' + @skip);
        FETCH NEXT FROM fv_db INTO @dbid;
        CONTINUE;
    END;

    /* ---------- target size ---------- */
    SET @target = ISNULL(@TargetLogSizeMB, @sizeMB);
    IF @maxSize NOT IN (-1, 268435456) AND @target > CONVERT(bigint, @maxSize) * 8 / 1024
    BEGIN
        SET @target = CONVERT(bigint, @maxSize) * 8 / 1024;
        RAISERROR(N'  The log has a max size; the grow-back target is capped at it.', 0, 1) WITH NOWAIT;
    END;
    SET @agMB = ISNULL(@AutoGrowthMB, CASE WHEN @target > 10240 THEN 512 WHEN @target >= 1024 THEN 256 ELSE 128 END);
    SET @msg = N'  Plan: ' + CASE WHEN @IsMI = 1 THEN N'no log backups of our own (Managed Instance)'
                                  ELSE CAST(@InitialLogBackups AS nvarchar(5)) + N' log backups to ' + @dir END
             + N', shrink in up to ' + CAST(@MaxShrinkPasses AS nvarchar(5)) + N' passes, grow back to '
             + CAST(@target AS nvarchar(20)) + N' MB (' + @ChunkMode + N'), then autogrowth '
             + CASE WHEN @AutoGrowthPercent IS NOT NULL THEN CAST(@AutoGrowthPercent AS nvarchar(5)) + N'%'
                    ELSE CAST(@agMB AS nvarchar(10)) + N' MB' END + N'.';
    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;

    SET @safeDb = @db;
    SELECT @safeDb = REPLACE(@safeDb, ch, N'_')
    FROM (VALUES (N'\'), (N'/'), (N':'), (N'*'), (N'?'), (N'"'), (N'<'), (N'>'), (N'|'), (N' ')) AS v(ch);

    /* ---------- log backups and shrink passes ---------- */
    SELECT @pass = 0, @stall = 0, @prev = @vlfBefore;
    WHILE 1 = 1
    BEGIN
        SET @nb = CASE WHEN @IsMI = 1 THEN 0 WHEN @pass = 0 THEN @InitialLogBackups ELSE 1 END;
        IF @IsMI = 1 AND @pass > 0 AND @WhatIf = 0
        BEGIN
            SET @msg = N'  Waiting ' + CAST(@MIWaitSeconds AS nvarchar(10)) + N' s for the automatic log backups.';
            RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
            WAITFOR DELAY @miDelay;
        END;

        WHILE @nb > 0 AND @err IS NULL
        BEGIN
            SET @stamp = CONVERT(varchar(8), GETDATE(), 112) + '_' + REPLACE(CONVERT(varchar(8), GETDATE(), 108), ':', '');
            SET @file = NULL;
            WHILE @file IS NULL
            BEGIN
                SET @seq = @seq + 1;
                SET @file = @dir + @sep + @safeDb + N'_LOG_' + @stamp + N'_fixvlf' + RIGHT('00' + CAST(@seq AS varchar(5)), 3) + N'.trn';
                BEGIN TRY
                    DELETE @fe;
                    INSERT @fe EXEC master.dbo.xp_fileexist @file;
                    IF EXISTS (SELECT 1 FROM @fe WHERE file_exists = 1) SET @file = NULL;   /* never reuse a file name */
                END TRY
                BEGIN CATCH END CATCH;
            END;
            SET @cmd = N'BACKUP LOG ' + QUOTENAME(@db) + N' TO DISK = N''' + REPLACE(@file, N'''', N'''''')
                     + N''' WITH NOINIT, CHECKSUM' + CASE WHEN @compress = 1 THEN N', COMPRESSION' ELSE N'' END
                     + @encClause + N', NAME = N''fix-vlfs log backup'';';
            RAISERROR(N'  > %s', 0, 1, @cmd) WITH NOWAIT;
            IF @WhatIf = 0
            BEGIN
                BEGIN TRY
                    EXEC (@cmd);
                    INSERT #fv_files (database_name, backup_file, taken_at) VALUES (@db, @file, GETDATE());
                END TRY
                BEGIN CATCH
                    SET @err = N'BACKUP LOG failed: ' + ERROR_MESSAGE();
                END CATCH;
            END;
            SET @nb = @nb - 1;
        END;
        IF @err IS NOT NULL BREAK;
        IF @pass > 0 AND @IsMI = 0 AND @WhatIf = 0 AND @PassDelaySeconds > 0 WAITFOR DELAY @delay;

        SET @pass = @pass + 1;
        SET @cmd = N'USE ' + QUOTENAME(@db) + N'; DBCC SHRINKFILE (' + CAST(@fid AS nvarchar(10)) + N', 1) WITH NO_INFOMSGS;';
        RAISERROR(N'  > %s', 0, 1, @cmd) WITH NOWAIT;
        IF @WhatIf = 1
        BEGIN
            SET @msg = N'  ...then repeat [one log backup, shrink] up to ' + CAST(@MaxShrinkPasses AS nvarchar(5))
                     + N' passes, until the VLF count stops falling for ' + CAST(@StallPasses AS nvarchar(5))
                     + N' passes or is ' + CAST(@ShrinkDoneVLFs AS nvarchar(5)) + N' or less.';
            RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
            BREAK;
        END;
        BEGIN TRY
            /* Not INSERT...EXEC: that wraps the call in a transaction and SHRINKFILE refuses it.
               Each pass returns SHRINKFILE's own one-row result set. */
            EXEC (@cmd);
            SET @shrunk = 1;
        END TRY
        BEGIN CATCH
            SET @err = N'DBCC SHRINKFILE failed: ' + ERROR_MESSAGE();
            BREAK;
        END CATCH;

        EXEC sp_executesql @CountSql, N'@dbid int, @fid int, @n int OUTPUT, @act int OUTPUT', @dbid, @fid, @n OUTPUT, @act OUTPUT;
        SELECT @mbShrink = CONVERT(bigint, size) * 8 / 1024 FROM sys.master_files WHERE database_id = @dbid AND file_id = @fid;
        SET @msg = N'  Pass ' + CAST(@pass AS nvarchar(5)) + N': ' + CAST(@n AS nvarchar(10)) + N' VLFs ('
                 + CAST(@act AS nvarchar(10)) + N' active), log ' + CAST(@mbShrink AS nvarchar(20)) + N' MB.';
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
        SET @vlfShrink = @n;

        IF @n <= @ShrinkDoneVLFs BEGIN SET @stop = N'down to ' + CAST(@n AS nvarchar(10)) + N' VLFs'; BREAK; END;
        IF @n >= @prev SET @stall = @stall + 1; ELSE SET @stall = 0;
        SET @prev = @n;
        IF @stall >= @StallPasses BEGIN SET @stop = N'stalled at ' + CAST(@n AS nvarchar(10)) + N' VLFs'; BREAK; END;
        IF @pass >= @MaxShrinkPasses BEGIN SET @stop = N'pass limit reached at ' + CAST(@n AS nvarchar(10)) + N' VLFs'; BREAK; END;
    END;

    IF @WhatIf = 0 AND @stop IS NOT NULL
    BEGIN
        SET @msg = N'  Shrink finished: ' + @stop + N'.';
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    END;
    IF @WhatIf = 0 AND @err IS NULL AND @stop NOT LIKE N'down to%'
    BEGIN
        SELECT @reuse = log_reuse_wait_desc FROM sys.databases WHERE database_id = @dbid;
        SELECT TOP (1) @oldTran = N'session ' + CAST(st.session_id AS nvarchar(10)) + N', open since '
                                + CONVERT(nvarchar(19), dt.database_transaction_begin_time, 120)
        FROM sys.dm_tran_database_transactions AS dt
        JOIN sys.dm_tran_session_transactions AS st ON st.transaction_id = dt.transaction_id
        WHERE dt.database_id = @dbid AND dt.database_transaction_begin_time IS NOT NULL
        ORDER BY dt.database_transaction_begin_time;
        SET @msg = N'  The log would not shrink further. log_reuse_wait_desc = ' + ISNULL(@reuse, N'?')
                 + N'. Oldest open transaction: ' + ISNULL(@oldTran, N'none') + N'.'
                 + CASE WHEN @reuse = N'NOTHING' THEN N' The active VLF is probably near the end of the file: run the script again after the log has wrapped (more activity and log backups).'
                        WHEN @reuse = N'AVAILABILITY_REPLICA' THEN N' A secondary has not hardened or redone the log yet: check the AG, then run again.'
                        WHEN @reuse IN (N'REPLICATION', N'LOGICAL_REPLICATION') THEN N' The log reader has not read the log yet: check replication/CDC, then run again.'
                        WHEN @reuse = N'ACTIVE_TRANSACTION' THEN N' Wait for that transaction to end, then run again.'
                        ELSE N'' END;
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
        SET @oldTran = NULL;
    END;
    IF @err IS NOT NULL
    BEGIN
        SET @msg = N'  ERROR: ' + @err;
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    END;

    /* ---------- grow back ---------- */
    IF @WhatIf = 1
    BEGIN
        SET @cur = 0;
        SET @pred = 0;
        RAISERROR(N'  Grow-back below assumes the shrink gets the log near-empty; the live run works from the real size.', 0, 1) WITH NOWAIT;
    END
    ELSE
    BEGIN
        SELECT @cur = CONVERT(bigint, size) * 8 / 1024 FROM sys.master_files WHERE database_id = @dbid AND file_id = @fid;
        EXEC sp_executesql @CountSql, N'@dbid int, @fid int, @n int OUTPUT, @act int OUTPUT', @dbid, @fid, @n OUTPUT, @act OUTPUT;
        SELECT @vlfShrink = @n, @mbShrink = @cur, @pred = @n;
        SET @free = NULL;
        BEGIN TRY
            EXEC sp_executesql N'SELECT @free = available_bytes / 1048576 FROM sys.dm_os_volume_stats(@dbid, @fid);',
                N'@dbid int, @fid int, @free bigint OUTPUT', @dbid, @fid, @free OUTPUT;
        END TRY
        BEGIN CATCH SET @free = NULL; END CATCH;
        IF @free IS NOT NULL AND @target - @cur > @free - 1024
        BEGIN
            SET @target = @cur + @free - 1024;
            SET @msg = N'  Not enough free disk for the full size: the target is cut to ' + CAST(@target AS nvarchar(20)) + N' MB (1 GB left free).';
            RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
        END;
    END;

    SET @steps = 0;
    IF @err IS NULL OR @shrunk = 1
    BEGIN
        IF @WhatIf = 0 AND @cur >= @target
        BEGIN
            SET @msg = N'  The log is already ' + CAST(@cur AS nvarchar(20)) + N' MB, at or above the target: no growth needed.';
            RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
        END;
        WHILE @cur < @target AND @steps < 5000
        BEGIN
            IF @ChunkMode = 'FIXED_4000' SET @next = @cur + 4000;
            ELSE IF @ChunkMode = 'SCALED'
                SET @next = @cur + CASE WHEN @target <= 8000 THEN @target ELSE CEILING(@target / 8.0) END;
            ELSE IF @ChunkMode = 'VERSION_AWARE' AND @Rule1of8 = 1
            BEGIN
                IF @cur < 8000 SET @next = 8000;
                ELSE
                BEGIN
                    SET @chunk = @cur / 8 - 1;                 /* just under 1/8 of the current size: 1 VLF */
                    IF @chunk > 8000 SET @chunk = 8000;
                    SET @next = @cur + @chunk;
                END;
            END
            ELSE SET @next = @cur + 8000;                      /* FIXED_8000, and VERSION_AWARE before SQL 2014 */
            IF @next > @target OR @target - @next < 64 SET @next = @target;   /* no tiny last growth */

            SET @g = @next - @cur;
            SET @pv = CASE WHEN @Rule1of8 = 1 AND @cur > 0 AND @g * 8 < @cur THEN 1
                           WHEN @Rule64MB = 1 AND @g <= 64 THEN 1
                           WHEN @g < 64 THEN 4
                           WHEN @g <= 1024 THEN 8
                           ELSE 16 END;
            SET @pred = @pred + @pv;
            SET @cmd = N'ALTER DATABASE ' + QUOTENAME(@db) + N' MODIFY FILE (NAME = N''' + REPLACE(@logName, N'''', N'''''')
                     + N''', SIZE = ' + CAST(@next AS nvarchar(20)) + N'MB);';
            RAISERROR(N'  > %s', 0, 1, @cmd) WITH NOWAIT;
            IF @WhatIf = 0
            BEGIN
                BEGIN TRY
                    EXEC (@cmd);
                END TRY
                BEGIN CATCH
                    SET @err = ISNULL(@err + N' | ', N'') + N'growth to ' + CAST(@next AS nvarchar(20)) + N' MB failed: ' + ERROR_MESSAGE();
                    SET @msg = N'  ERROR: ' + @err;
                    RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
                    BREAK;
                END CATCH;
            END;
            SET @cur = @next;
            SET @steps = @steps + 1;
        END;
        SET @msg = N'  ' + CAST(@steps AS nvarchar(10)) + N' growth step(s); expected VLFs after: about ' + CAST(@pred AS nvarchar(10))
                 + CASE WHEN @WhatIf = 1 THEN N' plus the few left after the shrink.' ELSE N'.' END;
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;

        /* ---------- autogrowth ---------- */
        SET @growthAfter = CASE WHEN @AutoGrowthPercent IS NOT NULL THEN CAST(@AutoGrowthPercent AS varchar(10)) + '%'
                                ELSE CAST(@agMB AS varchar(10)) + ' MB' END;
        SET @cmd = N'ALTER DATABASE ' + QUOTENAME(@db) + N' MODIFY FILE (NAME = N''' + REPLACE(@logName, N'''', N'''''')
                 + N''', FILEGROWTH = ' + CASE WHEN @AutoGrowthPercent IS NOT NULL THEN CAST(@AutoGrowthPercent AS nvarchar(10)) + N'%'
                                               ELSE CAST(@agMB AS nvarchar(10)) + N'MB' END + N');';
        RAISERROR(N'  > %s', 0, 1, @cmd) WITH NOWAIT;
        IF @WhatIf = 0
        BEGIN
            BEGIN TRY
                EXEC (@cmd);
            END TRY
            BEGIN CATCH
                SET @err = ISNULL(@err + N' | ', N'') + N'setting autogrowth failed: ' + ERROR_MESSAGE();
                SET @growthAfter = NULL;
            END CATCH;
        END;
    END;

    /* ---------- result ---------- */
    IF @WhatIf = 0
    BEGIN
        EXEC sp_executesql @CountSql, N'@dbid int, @fid int, @n int OUTPUT, @act int OUTPUT', @dbid, @fid, @n OUTPUT, @act OUTPUT;
        SELECT @vlfAfter = @n, @mbAfter = CONVERT(bigint, size) * 8 / 1024 FROM sys.master_files WHERE database_id = @dbid AND file_id = @fid;
        SET @outcome = CASE WHEN @err IS NOT NULL THEN N'ERROR: ' + @err
                            WHEN @stop NOT LIKE N'down to%' THEN N'PARTIAL: shrink ' + @stop + N' (log_reuse_wait_desc ' + ISNULL(@reuse, N'?') + N')'
                            ELSE N'DONE' END;
        SET @msg = N'  RESULT ' + QUOTENAME(@db) + N': VLFs ' + CAST(@vlfBefore AS nvarchar(10)) + N' -> '
                 + ISNULL(CAST(@vlfShrink AS nvarchar(10)), N'?') + N' after the shrink -> ' + CAST(@vlfAfter AS nvarchar(10))
                 + N' now; log ' + CAST(@sizeMB AS nvarchar(20)) + N' MB -> ' + CAST(@mbAfter AS nvarchar(20)) + N' MB. ' + @outcome;
        RAISERROR(N'%s', 0, 1, @msg) WITH NOWAIT;
    END
    ELSE SET @outcome = N'WHATIF: nothing changed';

    INSERT #fv_result (database_name, vlfs_before, log_mb_before, growth_before, vlfs_after_shrink, log_mb_after_shrink,
                       vlfs_after, log_mb_after, predicted_vlfs, growth_after, outcome)
    VALUES (@db, @vlfBefore, @sizeMB, @growthDesc, @vlfShrink, @mbShrink, @vlfAfter, @mbAfter, @pred, @growthAfter, @outcome);
    SET @reuse = NULL;

    FETCH NEXT FROM fv_db INTO @dbid;
END;
CLOSE fv_db; DEALLOCATE fv_db;

SELECT database_name, vlfs_before, log_mb_before, growth_before, vlfs_after_shrink, log_mb_after_shrink,
       vlfs_after, log_mb_after, predicted_vlfs, growth_after, outcome
FROM #fv_result ORDER BY vlfs_before DESC;

IF EXISTS (SELECT 1 FROM #fv_files)
BEGIN
    RAISERROR(N'', 0, 1) WITH NOWAIT;
    RAISERROR(N'KEEP THESE LOG BACKUPS: they are part of the log chain.', 0, 1) WITH NOWAIT;
    SELECT database_name, backup_file, taken_at FROM #fv_files ORDER BY taken_at, backup_file;
END;
