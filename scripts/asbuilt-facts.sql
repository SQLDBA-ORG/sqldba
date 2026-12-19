/* بسم الله الرحمن الرحيم  */
/* asbuilt-facts.sql: read-only facts for the as-built document of the SQLDBA.ORG sp_triage runner.
   One batch. It reads catalog views, DMVs, SERVERPROPERTY and msdb history, and writes only temp tables
   (#facts, #tf, #b, #dbs): no CREATE of any other object, no change to any setting, no DML outside #temp.
   Every part runs in its own TRY/CATCH through sp_executesql, so a view or column an older version lacks, or a
   permission this login does not hold, becomes a "Not collected" row instead of an error.
   SQL Server hides catalog rows a login may not see, without an error. So a part that lists logins, permissions,
   databases or files runs only when this login can see all of them; otherwise it says "Not collected" and why,
   instead of printing a partial list as if it were complete.
   Facts SQL Server cannot see (CPU model, page file, disk block size, patches, firewall) print "Not collected".
   Output: one result set. Section | Part | Item | Key | Value | Status | Source, in a fixed order.
   It never reads password hashes. Run it in master. */
SET NOCOUNT ON;
SET LOCK_TIMEOUT 10000;
DECLARE @sql NVARCHAR(MAX), @sec NVARCHAR(60), @p NVARCHAR(100), @cols NVARCHAR(MAX), @db SYSNAME, @x NVARCHAR(400);
DECLARE @params NVARCHAR(200) = N'@sec NVARCHAR(60), @p NVARCHAR(100)';
/* A DMV's row estimate can ask for a memory grant far above its few rows; on a busy or small server that query then
   waits (RESOURCE_SEMAPHORE) for minutes. Every query here is capped at 2% of the grant pool (SQL Server 2016 and later).
   Older versions take no hint. */
DECLARE @hint NVARCHAR(100) = N'';
IF CONVERT(INT, SERVERPROPERTY('ProductMajorVersion')) >= 13 SET @hint = N' OPTION (MAX_GRANT_PERCENT = 2)';
/* What this login can see. HAS_PERMS_BY_NAME counts grants through roles and honours a DENY. */
DECLARE @open BIT, @nc NVARCHAR(600);
DECLARE @sa BIT = CASE WHEN IS_SRVROLEMEMBER(N'sysadmin') = 1 THEN 1 ELSE 0 END;
DECLARE @vad BIT = CASE WHEN @sa = 1 OR HAS_PERMS_BY_NAME(NULL, NULL, N'VIEW ANY DEFINITION') = 1 THEN 1 ELSE 0 END;
DECLARE @vadb BIT = CASE WHEN @sa = 1 OR HAS_PERMS_BY_NAME(NULL, NULL, N'VIEW ANY DATABASE') = 1 THEN 1 ELSE 0 END;
DECLARE @mf BIT = CASE WHEN @vad = 1 OR HAS_PERMS_BY_NAME(NULL, NULL, N'ALTER ANY DATABASE') = 1 OR HAS_PERMS_BY_NAME(N'master', N'DATABASE', N'CREATE DATABASE') = 1 THEN 1 ELSE 0 END;
DECLARE @ncvad NVARCHAR(600) = N'Not collected (this login lacks VIEW ANY DEFINITION, so SQL Server would show it only part of this list)';
DECLARE @ncdb NVARCHAR(600) = N'Not collected (this login lacks VIEW ANY DATABASE, so SQL Server would show it only some databases)';
DECLARE @ncmf NVARCHAR(600) = N'Not collected (this login lacks VIEW ANY DEFINITION, so SQL Server would show it only some database files)';
IF OBJECT_ID(N'tempdb..#facts') IS NOT NULL DROP TABLE #facts;
CREATE TABLE #facts
(
	Seq INT IDENTITY(1,1) NOT NULL PRIMARY KEY CLUSTERED
	, Section NVARCHAR(60) NOT NULL
	, Part NVARCHAR(100) NOT NULL
	, Item NVARCHAR(400) NULL
	, [Key] NVARCHAR(128) NOT NULL
	, Value NVARCHAR(4000) NULL
	, Status NVARCHAR(600) NOT NULL DEFAULT (N'Collected')
	, Source NVARCHAR(200) NULL
);

/* ---- 00 Collector: who collected, with which rights ---- */
SET @sec = N'00 Collector'; SET @p = N'This collection';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''This collection'', v.k, v.v, N''SUSER_SNAME, IS_SRVROLEMEMBER, HAS_PERMS_BY_NAME''
	FROM (VALUES
		(1, N''Login used'', CONVERT(NVARCHAR(4000), SUSER_SNAME()))
		, (2, N''sysadmin'', CASE IS_SRVROLEMEMBER(N''sysadmin'') WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (3, N''VIEW SERVER STATE'', CASE HAS_PERMS_BY_NAME(NULL, NULL, N''VIEW SERVER STATE'') WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (4, N''VIEW ANY DEFINITION'', CASE HAS_PERMS_BY_NAME(NULL, NULL, N''VIEW ANY DEFINITION'') WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (5, N''Collected at (UTC)'', CONVERT(NVARCHAR(30), SYSUTCDATETIME(), 126) + N''Z'')
		, (6, N''Collected at (server clock)'', CONVERT(NVARCHAR(30), SYSDATETIME(), 120))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 01 Identity ---- */
SET @sec = N'01 Identity'; SET @p = N'Instance';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''Instance'', v.k, v.v, N''SERVERPROPERTY, @@VERSION''
	FROM (VALUES
		(1, N''Server name'', CONVERT(NVARCHAR(4000), @@SERVERNAME))
		, (2, N''Machine name'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''MachineName'')))
		, (3, N''Physical computer name'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''ComputerNamePhysicalNetBIOS'')))
		, (4, N''Instance name'', ISNULL(CONVERT(NVARCHAR(4000), SERVERPROPERTY(''InstanceName'')), N''(default instance)''))
		, (5, N''Edition'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''Edition'')))
		, (6, N''Version'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''ProductVersion'')))
		, (7, N''Level'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''ProductLevel'')))
		, (8, N''Update level'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''ProductUpdateLevel'')))
		, (9, N''Update reference'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''ProductUpdateReference'')))
		, (10, N''Server collation'', CONVERT(NVARCHAR(4000), SERVERPROPERTY(''Collation'')))
		, (11, N''Clustered (failover cluster instance)'', CASE CONVERT(INT, SERVERPROPERTY(''IsClustered'')) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (12, N''Always On availability groups enabled'', CASE CONVERT(INT, SERVERPROPERTY(''IsHadrEnabled'')) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (13, N''Authentication mode'', CASE CONVERT(INT, SERVERPROPERTY(''IsIntegratedSecurityOnly'')) WHEN 1 THEN N''Windows authentication only'' ELSE N''SQL Server and Windows authentication'' END)
		, (14, N''Full-text installed'', CASE CONVERT(INT, SERVERPROPERTY(''IsFullTextInstalled'')) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (15, N''Version string'', REPLACE(REPLACE(REPLACE(CONVERT(NVARCHAR(4000), @@VERSION), NCHAR(13), N''''), NCHAR(10), N''; ''), NCHAR(9), N'' ''))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 02 OS and hardware ---- */
SET @sec = N'02 OS and hardware'; SET @p = N'CPU and memory';
BEGIN TRY
	SET @cols = N'(1, N''Logical CPUs'', CONVERT(NVARCHAR(4000), i.cpu_count)), (2, N''Hyperthread ratio'', CONVERT(NVARCHAR(4000), i.hyperthread_ratio))';
	IF COL_LENGTH(N'sys.dm_os_sys_info', N'socket_count') IS NOT NULL
		SET @cols += N', (3, N''Sockets'', CONVERT(NVARCHAR(4000), i.socket_count)), (4, N''Cores per socket'', CONVERT(NVARCHAR(4000), i.cores_per_socket))';
	IF COL_LENGTH(N'sys.dm_os_sys_info', N'numa_node_count') IS NOT NULL
		SET @cols += N', (5, N''NUMA nodes'', CONVERT(NVARCHAR(4000), i.numa_node_count))';
	SET @cols += N', (6, N''Physical memory (MB)'', CONVERT(NVARCHAR(4000), i.physical_memory_kb / 1024))'
		+ N', (7, N''Virtual machine type'', CONVERT(NVARCHAR(4000), i.virtual_machine_type_desc))'
		+ N', (8, N''SQL Server started'', CONVERT(NVARCHAR(30), i.sqlserver_start_time, 120))';
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''Server'', v.k, v.v, N''sys.dm_os_sys_info'' FROM (SELECT TOP (1) * FROM sys.dm_os_sys_info) AS i CROSS APPLY (VALUES ' + @cols + N') v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Memory';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''Server'', v.k, v.v, N''sys.dm_os_sys_memory, sys.dm_os_process_memory''
	FROM (SELECT TOP (1) * FROM sys.dm_os_sys_memory) AS m CROSS JOIN (SELECT TOP (1) * FROM sys.dm_os_process_memory) AS pm
	CROSS APPLY (VALUES
		(1, N''Total physical memory (MB)'', CONVERT(NVARCHAR(4000), m.total_physical_memory_kb / 1024))
		, (2, N''Available physical memory (MB)'', CONVERT(NVARCHAR(4000), m.available_physical_memory_kb / 1024))
		, (3, N''Commit limit, physical memory plus page files (MB)'', CONVERT(NVARCHAR(4000), m.total_page_file_kb / 1024))
		, (4, N''Memory state'', CONVERT(NVARCHAR(4000), m.system_memory_state_desc))
		, (5, N''SQL Server memory committed (MB)'', CONVERT(NVARCHAR(4000), pm.virtual_address_space_committed_kb / 1024))
		, (6, N''Locked pages in use (MB)'', CONVERT(NVARCHAR(4000), pm.locked_page_allocations_kb / 1024))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Operating system';
BEGIN TRY
	IF OBJECT_ID(N'sys.dm_os_host_info') IS NOT NULL
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, N''Server'', v.k, v.v, N''sys.dm_os_host_info'' FROM (SELECT TOP (1) * FROM sys.dm_os_host_info) AS h
		CROSS APPLY (VALUES
			(1, N''Platform'', CONVERT(NVARCHAR(4000), h.host_platform))
			, (2, N''Distribution'', CONVERT(NVARCHAR(4000), h.host_distribution))
			, (3, N''Release'', CONVERT(NVARCHAR(4000), h.host_release))
			, (4, N''Service pack level'', CONVERT(NVARCHAR(4000), h.host_service_pack_level))
			, (5, N''SKU'', CONVERT(NVARCHAR(4000), h.host_sku))
			, (6, N''Language id'', CONVERT(NVARCHAR(4000), h.os_language_version))
		) v(o, k, v) ORDER BY v.o' + @hint + N';';
	ELSE
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, N''Server'', v.k, v.v, N''sys.dm_os_windows_info'' FROM (SELECT TOP (1) * FROM sys.dm_os_windows_info) AS w
		CROSS APPLY (VALUES
			(1, N''Platform'', N''Windows'')
			, (3, N''Release'', CONVERT(NVARCHAR(4000), w.windows_release))
			, (4, N''Service pack level'', CONVERT(NVARCHAR(4000), w.windows_service_pack_level))
			, (5, N''SKU'', CONVERT(NVARCHAR(4000), w.windows_sku))
			, (6, N''Language id'', CONVERT(NVARCHAR(4000), w.os_language_version))
		) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Outside SQL Server';
INSERT #facts (Section, Part, Item, [Key], Value, Status)
SELECT @sec, @p, v.k, N'Value', NULL, N'Not collected (outside SQL Server: no SQL source; fill in by hand)'
FROM (VALUES (1, N'CPU model'), (2, N'Hardware vendor and BIOS'), (3, N'Page file size and location'), (4, N'Disk block size, RAID and volume labels'), (5, N'Windows updates installed'), (6, N'Firewall rules'))
	v(o, k) ORDER BY v.o;

/* ---- 03 Services and network ---- */
SET @sec = N'03 Services and network'; SET @p = N'Services';
BEGIN TRY
	SET @cols = N'(1, N''Service account'', CONVERT(NVARCHAR(4000), s.service_account))
		, (2, N''Startup type'', CONVERT(NVARCHAR(4000), s.startup_type_desc))
		, (3, N''Status'', CONVERT(NVARCHAR(4000), s.status_desc))
		, (4, N''Last started'', CONVERT(NVARCHAR(30), s.last_startup_time, 120))
		, (5, N''Clustered'', CONVERT(NVARCHAR(4000), s.is_clustered))';
	IF COL_LENGTH(N'sys.dm_server_services', N'instant_file_initialization_enabled') IS NOT NULL
		SET @cols += N', (6, N''Instant file initialization'', CONVERT(NVARCHAR(4000), s.instant_file_initialization_enabled))';
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), s.servicename), v.k, v.v, N''sys.dm_server_services'' FROM sys.dm_server_services AS s
	CROSS APPLY (VALUES ' + @cols + N') v(o, k, v) ORDER BY s.servicename, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Network settings (registry, as SQL Server shows it)';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p
		, CASE WHEN r.registry_key LIKE N''%\SuperSocketNetLib\Tcp\IPAll'' THEN N''TCP (all IP addresses)''
			WHEN r.registry_key LIKE N''%\SuperSocketNetLib\Tcp'' THEN N''TCP''
			WHEN r.registry_key LIKE N''%\SuperSocketNetLib\Np'' THEN N''Named pipes''
			WHEN r.registry_key LIKE N''%\SuperSocketNetLib\Sm'' THEN N''Shared memory''
			ELSE N''Network library'' END
		, CONVERT(NVARCHAR(128), r.value_name), CONVERT(NVARCHAR(4000), r.value_data), N''sys.dm_server_registry''
	FROM sys.dm_server_registry AS r
	WHERE (r.registry_key LIKE N''%\SuperSocketNetLib\Tcp\IPAll'' AND r.value_name IN (N''TcpPort'', N''TcpDynamicPorts''))
		OR (r.registry_key LIKE N''%\SuperSocketNetLib\Tcp'' AND r.value_name IN (N''Enabled'', N''ListenOnAllIPs''))
		OR (r.registry_key LIKE N''%\SuperSocketNetLib\Np'' AND r.value_name = N''Enabled'')
		OR (r.registry_key LIKE N''%\SuperSocketNetLib\Sm'' AND r.value_name = N''Enabled'')
	ORDER BY r.registry_key, r.value_name' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (sys.dm_server_registry returned no network rows to this login)');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Encryption and visibility';
INSERT #facts (Section, Part, Item, [Key], Value, Status)
SELECT @sec, @p, N'This instance', v.k, NULL, N'Not collected (not exposed to SQL queries; see SQL Server Configuration Manager, Protocols, Properties)'
FROM (VALUES (1, N'Force encryption'), (2, N'Certificate'), (3, N'Hide instance')) v(o, k) ORDER BY v.o;
SET @p = N'This connection';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''Runner connection'', v.k, v.v, N''sys.dm_exec_connections''
	FROM sys.dm_exec_connections AS c CROSS APPLY (VALUES
		(1, N''Transport'', CONVERT(NVARCHAR(4000), c.net_transport))
		, (2, N''Encrypted'', CONVERT(NVARCHAR(4000), c.encrypt_option))
		, (3, N''Authentication'', CONVERT(NVARCHAR(4000), c.auth_scheme))
		, (4, N''Server TCP port'', CONVERT(NVARCHAR(4000), c.local_tcp_port))
	) v(o, k, v) WHERE c.session_id = @@SPID AND c.parent_connection_id IS NULL ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 04 Configuration ---- */
SET @sec = N'04 Configuration'; SET @p = N'Server settings (sys.configurations)';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), c.name), v.k, v.v, N''sys.configurations''
	FROM sys.configurations AS c CROSS APPLY (VALUES
		(1, N''Value in use'', CONVERT(NVARCHAR(4000), c.value_in_use))
		, (2, N''Configured value'', CONVERT(NVARCHAR(4000), c.value))
		, (3, N''Advanced'', CASE CONVERT(INT, c.is_advanced) WHEN 1 THEN N''yes'' ELSE N''no'' END)
	) v(o, k, v) ORDER BY c.name, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Global trace flags';
BEGIN TRY
	IF OBJECT_ID(N'tempdb..#tf') IS NOT NULL DROP TABLE #tf;
	CREATE TABLE #tf (TraceFlag INT NULL, Status INT NULL, Global INT NULL, Session INT NULL);
	INSERT #tf EXEC (N'DBCC TRACESTATUS(-1) WITH NO_INFOMSGS');
	INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N'Trace flag ' + CONVERT(NVARCHAR(12), TraceFlag), N'Status', CASE Status WHEN 1 THEN N'on' ELSE N'off' END, N'DBCC TRACESTATUS(-1)'
	FROM #tf WHERE Global = 1 ORDER BY TraceFlag;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'no global trace flags', N'DBCC TRACESTATUS(-1)');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Startup parameters';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), r.value_name), N''Value'', CONVERT(NVARCHAR(4000), r.value_data), N''sys.dm_server_registry''
	FROM sys.dm_server_registry AS r WHERE r.value_name LIKE N''SQLArg%'' ORDER BY r.value_name' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (sys.dm_server_registry returned no startup parameters to this login)');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 05 Storage ---- */
SET @sec = N'05 Storage'; SET @p = N'Volumes that hold database files';
SET @nc = CASE WHEN @vadb = 0 THEN @ncdb WHEN @mf = 0 THEN @ncmf END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), x.volume_mount_point), v.k, v.v, N''sys.dm_os_volume_stats''
	FROM (
		SELECT vs.volume_mount_point, MAX(vs.logical_volume_name) AS logical_volume_name, MAX(vs.file_system_type) AS file_system_type
			, MAX(vs.total_bytes) AS total_bytes, MIN(vs.available_bytes) AS available_bytes, COUNT(*) AS files
		FROM sys.master_files AS mf JOIN sys.databases AS d ON d.database_id = mf.database_id AND d.state = 0
		CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) AS vs
		GROUP BY vs.volume_mount_point
	) AS x CROSS APPLY (VALUES
		(1, N''Label'', CONVERT(NVARCHAR(4000), x.logical_volume_name))
		, (2, N''File system'', CONVERT(NVARCHAR(4000), x.file_system_type))
		, (3, N''Size (GB)'', CONVERT(NVARCHAR(4000), CONVERT(DECIMAL(18,1), x.total_bytes / 1073741824.0)))
		, (4, N''Free (GB)'', CONVERT(NVARCHAR(4000), CONVERT(DECIMAL(18,1), x.available_bytes / 1073741824.0)))
		, (5, N''Free (%)'', CONVERT(NVARCHAR(4000), CONVERT(DECIMAL(5,1), 100.0 * x.available_bytes / NULLIF(x.total_bytes, 0))))
		, (6, N''Database files on it'', CONVERT(NVARCHAR(4000), x.files))
	) v(o, k, v) ORDER BY x.volume_mount_point, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Database files';
SET @nc = CASE WHEN @mf = 0 THEN @ncmf END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), ISNULL(DB_NAME(mf.database_id), N''database_id '' + CONVERT(NVARCHAR(12), mf.database_id)) + N'' / '' + mf.name), v.k, v.v, N''sys.master_files''
	FROM sys.master_files AS mf CROSS APPLY (VALUES
		(1, N''Type'', CONVERT(NVARCHAR(4000), mf.type_desc))
		, (2, N''Path'', CONVERT(NVARCHAR(4000), mf.physical_name))
		, (3, N''Size (MB)'', CONVERT(NVARCHAR(4000), CONVERT(BIGINT, mf.size) * 8 / 1024))
		, (4, N''Growth'', CASE WHEN mf.growth = 0 THEN N''none'' WHEN mf.is_percent_growth = 1 THEN CONVERT(NVARCHAR(20), mf.growth) + N'' %'' ELSE CONVERT(NVARCHAR(20), CONVERT(BIGINT, mf.growth) * 8 / 1024) + N'' MB'' END)
		, (5, N''Maximum size'', CASE mf.max_size WHEN -1 THEN N''unlimited'' WHEN 0 THEN N''no growth'' WHEN 268435456 THEN N''2 TB (log default)'' ELSE CONVERT(NVARCHAR(20), CONVERT(BIGINT, mf.max_size) * 8 / 1024) + N'' MB'' END)
		, (6, N''State'', CONVERT(NVARCHAR(4000), mf.state_desc))
	) v(o, k, v) ORDER BY mf.database_id, mf.file_id, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;

/* ---- 06 tempdb ---- */
SET @sec = N'06 tempdb'; SET @p = N'Summary';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''tempdb'', v.k, v.v, N''tempdb.sys.database_files, sys.dm_os_sys_info''
	FROM (
		SELECT SUM(CASE WHEN f.type = 0 THEN 1 ELSE 0 END) AS data_files, SUM(CASE WHEN f.type = 1 THEN 1 ELSE 0 END) AS log_files
			, COUNT(DISTINCT CASE WHEN f.type = 0 THEN f.size END) AS data_sizes
			, COUNT(DISTINCT CASE WHEN f.type = 0 THEN CONVERT(NVARCHAR(20), f.growth) + CONVERT(NVARCHAR(1), f.is_percent_growth) END) AS data_growths
		FROM tempdb.sys.database_files AS f
	) AS t CROSS JOIN (SELECT TOP (1) * FROM sys.dm_os_sys_info) AS i CROSS APPLY (VALUES
		(1, N''Data files'', CONVERT(NVARCHAR(4000), t.data_files))
		, (2, N''Log files'', CONVERT(NVARCHAR(4000), t.log_files))
		, (3, N''All data files the same size'', CASE t.data_sizes WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (4, N''All data files the same growth'', CASE t.data_growths WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (5, N''Logical CPUs (for reference)'', CONVERT(NVARCHAR(4000), i.cpu_count))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Files';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), f.name), v.k, v.v, N''tempdb.sys.database_files''
	FROM tempdb.sys.database_files AS f CROSS APPLY (VALUES
		(1, N''Type'', CONVERT(NVARCHAR(4000), f.type_desc))
		, (2, N''Path'', CONVERT(NVARCHAR(4000), f.physical_name))
		, (3, N''Size now (MB)'', CONVERT(NVARCHAR(4000), CONVERT(BIGINT, f.size) * 8 / 1024))
		, (4, N''Growth'', CASE WHEN f.growth = 0 THEN N''none'' WHEN f.is_percent_growth = 1 THEN CONVERT(NVARCHAR(20), f.growth) + N'' %'' ELSE CONVERT(NVARCHAR(20), CONVERT(BIGINT, f.growth) * 8 / 1024) + N'' MB'' END)
		, (5, N''Maximum size'', CASE f.max_size WHEN -1 THEN N''unlimited'' WHEN 0 THEN N''no growth'' WHEN 268435456 THEN N''2 TB (log default)'' ELSE CONVERT(NVARCHAR(20), CONVERT(BIGINT, f.max_size) * 8 / 1024) + N'' MB'' END)
	) v(o, k, v) ORDER BY f.file_id, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 07 Databases ---- */
SET @sec = N'07 Databases'; SET @p = N'Settings';
SET @nc = CASE WHEN @vadb = 0 THEN @ncdb END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @cols = N'(1, N''Owner'', CONVERT(NVARCHAR(4000), SUSER_SNAME(d.owner_sid)))
		, (2, N''Recovery model'', CONVERT(NVARCHAR(4000), d.recovery_model_desc))
		, (3, N''Compatibility level'', CONVERT(NVARCHAR(4000), d.compatibility_level))
		, (4, N''Collation'', CONVERT(NVARCHAR(4000), d.collation_name))
		, (5, N''Page verify'', CONVERT(NVARCHAR(4000), d.page_verify_option_desc))
		, (6, N''Auto close'', CASE CONVERT(INT, d.is_auto_close_on) WHEN 1 THEN N''on'' ELSE N''off'' END)
		, (7, N''Auto shrink'', CASE CONVERT(INT, d.is_auto_shrink_on) WHEN 1 THEN N''on'' ELSE N''off'' END)';
	IF COL_LENGTH(N'sys.databases', N'is_query_store_on') IS NOT NULL
		SET @cols += N', (8, N''Query Store'', CASE CONVERT(INT, d.is_query_store_on) WHEN 1 THEN N''on'' ELSE N''off'' END)';
	SET @cols += N', (9, N''Encrypted (TDE)'', CASE CONVERT(INT, d.is_encrypted) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (10, N''Trustworthy'', CASE CONVERT(INT, d.is_trustworthy_on) WHEN 1 THEN N''on'' ELSE N''off'' END)
		, (11, N''Cross-database ownership chaining'', CASE CONVERT(INT, d.is_db_chaining_on) WHEN 1 THEN N''on'' ELSE N''off'' END)';
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), d.name), v.k, v.v, N''sys.databases''
	FROM sys.databases AS d CROSS APPLY (VALUES ' + @cols + N') v(o, k, v) ORDER BY d.database_id, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'State and size';
SET @nc = CASE WHEN @vadb = 0 THEN @ncdb WHEN @mf = 0 THEN @ncmf END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), d.name), v.k, v.v, N''sys.databases, sys.master_files''
	FROM sys.databases AS d
	OUTER APPLY (SELECT SUM(CASE WHEN mf.type = 1 THEN 0 ELSE CONVERT(BIGINT, mf.size) END) * 8 / 1024 AS data_mb
		, SUM(CASE WHEN mf.type = 1 THEN CONVERT(BIGINT, mf.size) ELSE 0 END) * 8 / 1024 AS log_mb
		FROM sys.master_files AS mf WHERE mf.database_id = d.database_id) AS s
	CROSS APPLY (VALUES
		(1, N''State'', CONVERT(NVARCHAR(4000), d.state_desc))
		, (2, N''Read only'', CASE CONVERT(INT, d.is_read_only) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (3, N''User access'', CONVERT(NVARCHAR(4000), d.user_access_desc))
		, (4, N''Created'', CONVERT(NVARCHAR(30), d.create_date, 120))
		, (5, N''Data (MB)'', CONVERT(NVARCHAR(4000), s.data_mb))
		, (6, N''Log (MB)'', CONVERT(NVARCHAR(4000), s.log_mb))
		, (7, N''Log reuse waits on'', CONVERT(NVARCHAR(4000), d.log_reuse_wait_desc))
	) v(o, k, v) ORDER BY d.database_id, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;

/* ---- 08 Backups (msdb history) ---- */
SET @sec = N'08 Backups'; SET @p = N'Last backups';
SET @nc = CASE WHEN @vadb = 0 THEN @ncdb END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	IF OBJECT_ID(N'tempdb..#b') IS NOT NULL DROP TABLE #b;
	CREATE TABLE #b (database_name NVARCHAR(128) NOT NULL, type CHAR(1) NOT NULL, last_finish DATETIME NULL, last_id INT NULL);
	/* The newest backup of each type per database, as one row, so its date and its details agree. Rows a RESTORE copied in
	   from another server (log shipping, a refresh from production) are not this server's backups and are left out, as are
	   backups older than the database itself (an earlier database of the same name, or one restored over it). */
	SET @sql = N'INSERT #b (database_name, type, last_finish, last_id)
	SELECT x.database_name, x.type, x.backup_finish_date, x.backup_set_id
	FROM (
		SELECT bs.database_name, bs.type, bs.backup_finish_date, bs.backup_set_id
			, ROW_NUMBER() OVER (PARTITION BY bs.database_name, bs.type ORDER BY bs.backup_finish_date DESC, bs.backup_set_id DESC) AS rn
		FROM msdb.dbo.backupset AS bs
		JOIN sys.databases AS d ON d.name = bs.database_name COLLATE DATABASE_DEFAULT AND bs.backup_finish_date >= d.create_date
		WHERE bs.type IN (''D'', ''I'', ''L'') AND bs.backup_finish_date IS NOT NULL
			AND NOT (ISNULL(bs.server_name, @@SERVERNAME) COLLATE DATABASE_DEFAULT NOT IN (@@SERVERNAME, CONVERT(NVARCHAR(128), SERVERPROPERTY(''ServerName'')))
				AND EXISTS (SELECT 1 FROM msdb.dbo.restorehistory AS rh WHERE rh.backup_set_id = bs.backup_set_id))
	) AS x WHERE x.rn = 1' + @hint + N';';
	EXEC sys.sp_executesql @sql;
	SET @cols = N'CASE WHEN bs.key_algorithm IS NULL THEN N''no'' ELSE N''yes ('' + bs.key_algorithm + N'')'' END';
	IF COL_LENGTH(N'msdb.dbo.backupset', N'key_algorithm') IS NULL SET @cols = N'N''not recorded on this version''';
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), d.name), v.k, v.v, N''msdb.dbo.backupset, backupmediafamily''
	FROM sys.databases AS d
	LEFT JOIN #b AS f ON f.database_name = d.name COLLATE DATABASE_DEFAULT AND f.type = ''D''
	LEFT JOIN #b AS i ON i.database_name = d.name COLLATE DATABASE_DEFAULT AND i.type = ''I''
	LEFT JOIN #b AS l ON l.database_name = d.name COLLATE DATABASE_DEFAULT AND l.type = ''L''
	LEFT JOIN msdb.dbo.backupset AS bs ON bs.backup_set_id = f.last_id
	OUTER APPLY (SELECT TOP (1) mf.physical_device_name FROM msdb.dbo.backupmediafamily AS mf WHERE mf.media_set_id = bs.media_set_id ORDER BY mf.family_sequence_number) AS dev
	CROSS APPLY (VALUES
		(1, N''Last full'', COALESCE(CONVERT(NVARCHAR(30), f.last_finish, 120), N''none since this database was created or last restored''))
		, (2, N''Last differential'', COALESCE(CONVERT(NVARCHAR(30), i.last_finish, 120), N''none since this database was created or last restored''))
		, (3, N''Last log'', CASE WHEN d.recovery_model = 3 THEN N''not used (simple recovery)'' ELSE COALESCE(CONVERT(NVARCHAR(30), l.last_finish, 120), N''none since this database was created or last restored'') END)
		, (4, N''Last full went to'', CONVERT(NVARCHAR(4000), dev.physical_device_name))
		, (5, N''Last full has checksums'', CASE WHEN bs.backup_set_id IS NULL THEN NULL WHEN bs.has_backup_checksums = 1 THEN N''yes'' ELSE N''no'' END)
		, (6, N''Last full compressed'', CASE WHEN bs.backup_set_id IS NULL THEN NULL WHEN bs.compressed_backup_size < bs.backup_size THEN N''yes'' ELSE N''no'' END)
		, (7, N''Last full encrypted'', CASE WHEN bs.backup_set_id IS NULL THEN NULL ELSE ' + @cols + N' END)
		, (8, N''Last full copy-only'', CASE WHEN bs.backup_set_id IS NULL THEN NULL WHEN bs.is_copy_only = 1 THEN N''yes'' ELSE N''no'' END)
	) v(o, k, v) WHERE d.database_id <> 2 ORDER BY d.database_id, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Backup history';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''msdb'', v.k, v.v, N''msdb.dbo.backupset, restorehistory; sys.backup_devices''
	FROM (VALUES
		(1, N''Oldest backup in the history'', (SELECT CONVERT(NVARCHAR(30), MIN(backup_start_date), 120) FROM msdb.dbo.backupset))
		, (2, N''Backups in the history'', (SELECT CONVERT(NVARCHAR(30), COUNT_BIG(*)) FROM msdb.dbo.backupset))
		, (3, N''Last restore on this server'', (SELECT TOP (1) CONVERT(NVARCHAR(30), r.restore_date, 120) + N'' ('' + r.destination_database_name + N'')'' FROM msdb.dbo.restorehistory AS r ORDER BY r.restore_date DESC))
		, (4, N''Backup devices defined'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.backup_devices))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 09 High availability ---- */
SET @sec = N'09 High availability';
IF CONVERT(INT, SERVERPROPERTY('IsHadrEnabled')) = 1
BEGIN
	SET @p = N'Availability groups';
	BEGIN TRY
		SET @cols = N'(2, N''Automated backup preference'', CONVERT(NVARCHAR(4000), ag.automated_backup_preference_desc))
			, (3, N''Failure condition level'', CONVERT(NVARCHAR(4000), ag.failure_condition_level))
			, (4, N''Health check timeout (ms)'', CONVERT(NVARCHAR(4000), ag.health_check_timeout))';
		IF COL_LENGTH(N'sys.availability_groups', N'cluster_type_desc') IS NOT NULL
			SET @cols += N', (1, N''Cluster type'', CONVERT(NVARCHAR(4000), ag.cluster_type_desc))';
		IF COL_LENGTH(N'sys.availability_groups', N'db_failover') IS NOT NULL
			SET @cols += N', (5, N''Database-level health detection'', CASE CONVERT(INT, ag.db_failover) WHEN 1 THEN N''on'' ELSE N''off'' END)';
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, CONVERT(NVARCHAR(400), ag.name), v.k, v.v, N''sys.availability_groups''
		FROM sys.availability_groups AS ag CROSS APPLY (VALUES ' + @cols + N') v(o, k, v) ORDER BY ag.name, v.o' + @hint + N';';
		EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
		IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
			INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Availability groups', N'enabled, but none defined', N'sys.availability_groups');
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
	SET @p = N'Replicas';
	BEGIN TRY
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, CONVERT(NVARCHAR(400), ag.name + N'' / '' + ar.replica_server_name), v.k, v.v, N''sys.availability_replicas, sys.dm_hadr_availability_replica_states''
		FROM sys.availability_replicas AS ar JOIN sys.availability_groups AS ag ON ag.group_id = ar.group_id
		LEFT JOIN sys.dm_hadr_availability_replica_states AS rs ON rs.replica_id = ar.replica_id
		CROSS APPLY (VALUES
			(1, N''Role'', CONVERT(NVARCHAR(4000), rs.role_desc))
			, (2, N''Availability mode'', CONVERT(NVARCHAR(4000), ar.availability_mode_desc))
			, (3, N''Failover mode'', CONVERT(NVARCHAR(4000), ar.failover_mode_desc))
			, (4, N''Readable secondary'', CONVERT(NVARCHAR(4000), ar.secondary_role_allow_connections_desc))
			, (5, N''Connected'', CONVERT(NVARCHAR(4000), rs.connected_state_desc))
			, (6, N''Synchronization health'', CONVERT(NVARCHAR(4000), rs.synchronization_health_desc))
		) v(o, k, v) ORDER BY ag.name, ar.replica_server_name, v.o' + @hint + N';';
		EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
		IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
	SET @p = N'Listeners';
	BEGIN TRY
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, CONVERT(NVARCHAR(400), ag.name + N'' / '' + l.dns_name), v.k, v.v, N''sys.availability_group_listeners''
		FROM sys.availability_group_listeners AS l JOIN sys.availability_groups AS ag ON ag.group_id = l.group_id
		CROSS APPLY (VALUES (1, N''Port'', CONVERT(NVARCHAR(4000), l.port)), (2, N''IP configuration'', CONVERT(NVARCHAR(4000), l.ip_configuration_string_from_cluster))) v(o, k, v)
		ORDER BY ag.name, l.dns_name, v.o' + @hint + N';';
		EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
		IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
	SET @p = N'Database replicas (lag)';
	BEGIN TRY
		SET @cols = N'(1, N''Synchronization state'', CONVERT(NVARCHAR(4000), drs.synchronization_state_desc))
			, (2, N''Synchronization health'', CONVERT(NVARCHAR(4000), drs.synchronization_health_desc))
			, (3, N''Log send queue (KB)'', CONVERT(NVARCHAR(4000), drs.log_send_queue_size))
			, (4, N''Redo queue (KB)'', CONVERT(NVARCHAR(4000), drs.redo_queue_size))
			, (6, N''Last commit'', CONVERT(NVARCHAR(30), drs.last_commit_time, 120))';
		IF COL_LENGTH(N'sys.dm_hadr_database_replica_states', N'secondary_lag_seconds') IS NOT NULL
			SET @cols += N', (5, N''Secondary lag (s)'', CONVERT(NVARCHAR(4000), drs.secondary_lag_seconds))';
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, CONVERT(NVARCHAR(400), ag.name + N'' / '' + ISNULL(DB_NAME(drs.database_id), N''database_id '' + CONVERT(NVARCHAR(12), drs.database_id)) + N'' / '' + ar.replica_server_name), v.k, v.v, N''sys.dm_hadr_database_replica_states''
		FROM sys.dm_hadr_database_replica_states AS drs
		JOIN sys.availability_replicas AS ar ON ar.replica_id = drs.replica_id
		JOIN sys.availability_groups AS ag ON ag.group_id = drs.group_id
		CROSS APPLY (VALUES ' + @cols + N') v(o, k, v) ORDER BY ag.name, ISNULL(DB_NAME(drs.database_id), N''database_id '' + CONVERT(NVARCHAR(12), drs.database_id)), ar.replica_server_name, v.o' + @hint + N';';
		EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
		IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
	SET @p = N'Cluster';
	BEGIN TRY
		SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
		SELECT @sec, @p, CONVERT(NVARCHAR(400), c.cluster_name), v.k, v.v, N''sys.dm_hadr_cluster''
		FROM (SELECT TOP (1) * FROM sys.dm_hadr_cluster) AS c CROSS APPLY (VALUES (1, N''Quorum type'', CONVERT(NVARCHAR(4000), c.quorum_type_desc)), (2, N''Quorum state'', CONVERT(NVARCHAR(4000), c.quorum_state_desc))) v(o, k, v)
		ORDER BY v.o' + @hint + N';';
		EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
		IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
END
ELSE
	INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, N'Availability groups', N'Always On', N'Enabled', N'no', N'SERVERPROPERTY(''IsHadrEnabled'')');
SET @p = N'Other high availability and replication';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''This instance'', v.k, v.v, N''sys.database_mirroring, sys.databases, msdb log shipping tables''
	FROM (VALUES
		(1, N''Databases with database mirroring'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.database_mirroring WHERE mirroring_guid IS NOT NULL))
		, (2, N''Log shipping primary databases'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM msdb.dbo.log_shipping_primary_databases))
		, (3, N''Log shipping secondary databases'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM msdb.dbo.log_shipping_secondary_databases))
		, (4, N''Published databases (replication)'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.databases WHERE is_published = 1 OR is_merge_published = 1))
		, (5, N''Subscribed databases (replication)'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.databases WHERE is_subscribed = 1))
		, (6, N''Distribution databases'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.databases WHERE is_distributor = 1))
	) v(o, k, v) ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 10 Server security (no password hashes) ---- */
SET @sec = N'10 Server security'; SET @p = N'Authentication';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''This instance'', v.k, v.v, N''SERVERPROPERTY, sys.server_principals''
	FROM (VALUES
		(1, N''Authentication mode'', CASE CONVERT(INT, SERVERPROPERTY(''IsIntegratedSecurityOnly'')) WHEN 1 THEN N''Windows authentication only'' ELSE N''SQL Server and Windows authentication'' END)
		, (2, N''The sa login (principal 1) is named'', (SELECT CONVERT(NVARCHAR(4000), name) FROM sys.server_principals WHERE principal_id = 1))
		, (3, N''The sa login is disabled'', (SELECT CASE CONVERT(INT, is_disabled) WHEN 1 THEN N''yes'' ELSE N''no'' END FROM sys.server_principals WHERE principal_id = 1))
	) v(o, k, v) WHERE v.o = 1 OR ' + CONVERT(NVARCHAR(1), @vad) + N' = 1 ORDER BY v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF @vad = 0
		INSERT #facts (Section, Part, Item, [Key], Value, Status)
		SELECT @sec, @p, N'This instance', v.k, NULL, N'Not collected (this login lacks VIEW ANY DEFINITION, so SQL Server hides the sa login from it)'
		FROM (VALUES (2, N'The sa login (principal 1) is named'), (3, N'The sa login is disabled')) v(o, k) ORDER BY v.o;
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'This instance', N'Login audit level', NULL, N'Not collected (not exposed to SQL queries; see SSMS, Server properties, Security)');
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
SET @p = N'Logins';
SET @nc = CASE WHEN @vad = 0 THEN @ncvad END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), sp.name), v.k, v.v, N''sys.server_principals, sys.sql_logins, sys.server_role_members''
	FROM sys.server_principals AS sp
	LEFT JOIN sys.sql_logins AS sl ON sl.principal_id = sp.principal_id
	OUTER APPLY (SELECT STUFF((SELECT N'', '' + r.name FROM sys.server_role_members AS m JOIN sys.server_principals AS r ON r.principal_id = m.role_principal_id
		WHERE m.member_principal_id = sp.principal_id ORDER BY r.name FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(4000)''), 1, 2, N'''') AS roles) AS rl
	CROSS APPLY (VALUES
		(1, N''Type'', CONVERT(NVARCHAR(4000), sp.type_desc))
		, (2, N''Disabled'', CASE CONVERT(INT, sp.is_disabled) WHEN 1 THEN N''yes'' ELSE N''no'' END)
		, (3, N''Server roles'', ISNULL(rl.roles, N''(none)''))
		, (4, N''Default database'', CONVERT(NVARCHAR(4000), sp.default_database_name))
		, (5, N''Password policy'', CASE WHEN sl.principal_id IS NULL THEN N''n/a'' WHEN sl.is_policy_checked = 1 THEN N''on'' ELSE N''off'' END)
		, (6, N''Password expiry'', CASE WHEN sl.principal_id IS NULL THEN N''n/a'' WHEN sl.is_expiration_checked = 1 THEN N''on'' ELSE N''off'' END)
		, (7, N''Created'', CONVERT(NVARCHAR(30), sp.create_date, 120))
	) v(o, k, v)
	WHERE sp.type IN (''S'', ''U'', ''G'', ''E'', ''X'') AND sp.name NOT LIKE N''##%''
	ORDER BY sp.name, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p) INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Status', N'none returned (none exist, or this login cannot see them)', NULL);
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Server permissions granted or denied (beyond CONNECT SQL)';
SET @nc = CASE WHEN @vad = 0 THEN @ncvad END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), g.name), CONVERT(NVARCHAR(128), p.permission_name), CONVERT(NVARCHAR(4000), p.state_desc + CASE WHEN p.class = 100 THEN N'''' ELSE N'' (on '' + p.class_desc + N'')'' END), N''sys.server_permissions''
	FROM sys.server_permissions AS p JOIN sys.server_principals AS g ON g.principal_id = p.grantee_principal_id
	WHERE g.name NOT LIKE N''##%'' AND NOT (p.permission_name = N''CONNECT SQL'' AND p.state IN (''G'', ''W''))
		AND NOT (p.class = 105 AND g.name = N''public'' AND p.permission_name = N''CONNECT'')
		AND NOT (g.name = N''public'' AND p.permission_name = N''VIEW ANY DATABASE'')
	ORDER BY g.name, p.permission_name' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Permissions', N'none beyond the defaults', N'sys.server_permissions');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Credentials';
SET @nc = CASE WHEN @vad = 0 THEN @ncvad END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), c.name), v.k, v.v, N''sys.credentials''
	FROM sys.credentials AS c CROSS APPLY (VALUES (1, N''Identity'', CONVERT(NVARCHAR(4000), c.credential_identity)), (2, N''Created'', CONVERT(NVARCHAR(30), c.create_date, 120))) v(o, k, v)
	ORDER BY c.name, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Credentials', N'no credentials defined', N'sys.credentials');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Audits';
SET @nc = CASE WHEN @vad = 0 THEN @ncvad END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, N''Audit: '' + CONVERT(NVARCHAR(390), a.name), v.k, v.v, N''sys.server_audits''
	FROM sys.server_audits AS a CROSS APPLY (VALUES (1, N''Writes to'', CONVERT(NVARCHAR(4000), a.type_desc)), (2, N''On failure'', CONVERT(NVARCHAR(4000), a.on_failure_desc)), (3, N''Enabled'', CASE CONVERT(INT, a.is_state_enabled) WHEN 1 THEN N''yes'' ELSE N''no'' END)) v(o, k, v)
	UNION ALL
	SELECT @sec, @p, N''Specification: '' + CONVERT(NVARCHAR(390), s.name), v.k, v.v, N''sys.server_audit_specifications''
	FROM sys.server_audit_specifications AS s LEFT JOIN sys.server_audits AS a ON a.audit_guid = s.audit_guid
	CROSS APPLY (VALUES (1, N''Writes to'', CONVERT(NVARCHAR(4000), N''audit '' + a.name)), (2, N''On failure'', CONVERT(NVARCHAR(4000), NULL)), (3, N''Enabled'', CASE CONVERT(INT, s.is_state_enabled) WHEN 1 THEN N''yes'' ELSE N''no'' END)) v(o, k, v)' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Writes to', N'no server audits defined', N'sys.server_audits');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Certificates in master';
SET @nc = CASE WHEN @vad = 0 THEN @ncvad END;
IF @nc IS NOT NULL INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, @nc);
ELSE BEGIN
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), c.name), v.k, v.v, N''master.sys.certificates''
	FROM master.sys.certificates AS c CROSS APPLY (VALUES
		(1, N''Subject'', CONVERT(NVARCHAR(4000), c.subject))
		, (2, N''Expires'', CONVERT(NVARCHAR(30), c.expiry_date, 120))
		, (3, N''Private key protected by'', CONVERT(NVARCHAR(4000), c.pvt_key_encryption_type_desc))
	) v(o, k, v) WHERE c.name NOT LIKE N''##%'' ORDER BY c.name, v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'Subject', N'no user certificates in master', N'master.sys.certificates');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;
END;
SET @p = N'Transparent data encryption';
BEGIN TRY
	SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
	SELECT @sec, @p, CONVERT(NVARCHAR(400), ISNULL(DB_NAME(k.database_id), N''database_id '' + CONVERT(NVARCHAR(12), k.database_id))), v.k, v.v, N''sys.dm_database_encryption_keys''
	FROM sys.dm_database_encryption_keys AS k CROSS APPLY (VALUES
		(1, N''State'', CASE k.encryption_state WHEN 0 THEN N''no key'' WHEN 1 THEN N''unencrypted'' WHEN 2 THEN N''encrypting'' WHEN 3 THEN N''encrypted'' WHEN 4 THEN N''key change'' WHEN 5 THEN N''decrypting'' WHEN 6 THEN N''protection change'' ELSE CONVERT(NVARCHAR(10), k.encryption_state) END)
		, (2, N''Algorithm'', CONVERT(NVARCHAR(4000), k.key_algorithm) + N'' '' + CONVERT(NVARCHAR(10), k.key_length))
	) v(o, k, v) ORDER BY ISNULL(DB_NAME(k.database_id), N''database_id '' + CONVERT(NVARCHAR(12), k.database_id)), v.o' + @hint + N';';
	EXEC sys.sp_executesql @sql, @params, @sec = @sec, @p = @p;
	IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec AND Part = @p)
		INSERT #facts (Section, Part, Item, [Key], Value, Source) VALUES (@sec, @p, N'(none)', N'State', N'no database encryption keys', N'sys.dm_database_encryption_keys');
END TRY
BEGIN CATCH
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
END CATCH;

/* ---- 11 Database security: one read per online database this login can open ---- */
SET @sec = N'11 Database security'; SET @p = N'Per database';
IF OBJECT_ID(N'tempdb..#dbs') IS NOT NULL DROP TABLE #dbs;
CREATE TABLE #dbs (database_id INT NOT NULL, name SYSNAME NOT NULL, can_open BIT NOT NULL);
IF @vadb = 0 OR @vad = 0
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, CASE WHEN @vadb = 0 THEN @ncdb ELSE @ncvad END);
ELSE
BEGIN
	BEGIN TRY
		INSERT #dbs (database_id, name, can_open) SELECT database_id, name, CASE WHEN HAS_DBACCESS(name) = 1 THEN 1 ELSE 0 END FROM sys.databases WHERE state = 0 AND database_id <> 2;
	END TRY
	BEGIN CATCH
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
	END CATCH;
END;
SET @sql = N'INSERT #facts (Section, Part, Item, [Key], Value, Source)
SELECT @sec, @p, CONVERT(NVARCHAR(400), @d), v.k, v.v, N''sys.database_principals, sys.database_role_members, sys.database_permissions''
FROM (VALUES
	(1, N''Users'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.database_principals WHERE type IN (''S'', ''U'', ''G'', ''E'', ''X'') AND principal_id > 4 AND is_fixed_role = 0))
	, (2, N''Orphaned SQL users'', (SELECT CONVERT(NVARCHAR(30), COUNT(*)) FROM sys.database_principals AS dp LEFT JOIN sys.server_principals AS sp ON sp.sid = dp.sid
		WHERE dp.type = ''S'' AND dp.principal_id > 4 AND dp.authentication_type = 1 AND sp.sid IS NULL))
	, (3, N''db_owner members (besides dbo)'', ISNULL(STUFF((SELECT N'', '' + m.name FROM sys.database_role_members AS rm JOIN sys.database_principals AS r ON r.principal_id = rm.role_principal_id
		JOIN sys.database_principals AS m ON m.principal_id = rm.member_principal_id WHERE r.name = N''db_owner'' AND m.principal_id <> 1 ORDER BY m.name FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(4000)''), 1, 2, N''''), N''(none)''))
	, (4, N''guest can connect'', CASE WHEN EXISTS (SELECT 1 FROM sys.database_permissions WHERE grantee_principal_id = 2 AND permission_name = N''CONNECT'' AND state IN (''G'', ''W'')) THEN N''yes'' ELSE N''no'' END)
) v(o, k, v) ORDER BY v.o' + @hint + N';';
DECLARE dbs CURSOR LOCAL FAST_FORWARD FOR SELECT name, can_open FROM #dbs ORDER BY database_id;
OPEN dbs;
FETCH NEXT FROM dbs INTO @db, @open;
WHILE @@FETCH_STATUS = 0
BEGIN
	IF @open = 0
		INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, CONVERT(NVARCHAR(400), @db), N'Status', NULL, N'Not collected (this login cannot open this database)');
	ELSE
	BEGIN
		BEGIN TRY
			SET @x = QUOTENAME(@db) + N'.sys.sp_executesql';
			EXEC @x @sql, N'@sec NVARCHAR(60), @p NVARCHAR(100), @d SYSNAME', @sec = @sec, @p = @p, @d = @db;
		END TRY
		BEGIN CATCH
			INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, CONVERT(NVARCHAR(400), @db), N'Status', NULL, N'Not collected (error ' + CONVERT(NVARCHAR(12), ERROR_NUMBER()) + N': ' + LEFT(ERROR_MESSAGE(), 400) + N')');
		END CATCH;
	END;
	FETCH NEXT FROM dbs INTO @db, @open;
END
CLOSE dbs;
DEALLOCATE dbs;
IF NOT EXISTS (SELECT 1 FROM #facts WHERE Section = @sec)
	INSERT #facts (Section, Part, Item, [Key], Value, Status) VALUES (@sec, @p, N'(all)', N'-', NULL, N'Not collected (this login can open no database)');

SELECT Section, Part, ISNULL(Item, N'(unnamed)') AS Item, [Key], Value, Status, Source FROM #facts ORDER BY Seq;
DROP TABLE #facts;
