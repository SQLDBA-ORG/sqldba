/* =====================================================================
   SQLDBA.ORG mi-probe.sql  (read-only, MI-PROBE-01)       2026-12-08
   For Azure SQL Managed Instance; also runs on SQL Server 2017+.
   ---------------------------------------------------------------------
   What it does : asks the instance ~75 small questions and returns ONE
                  grid: section, probe, ok, error_number, message, value.
   What it never does : change a setting, write a table, create anything
                  outside tempdb #temp, call xp_cmdshell, sp_configure
                  (with arguments), RECONFIGURE, or any service control.
   Each probe runs in its own sp_executesql inside TRY/CATCH, so a
   probe that is not supported shows as ok=0 with the error, and the
   script carries on.
   Locks: LOCK_TIMEOUT 5 s, READ UNCOMMITTED, so it never waits long.
   Run  : SSMS, connected to the instance, database master, F5.
   Send : click the grid's top-left corner, right-click, "Copy with
          Headers", paste into a .txt file and send it to SQLDBA.ORG.
          The grid holds server, login, service account, linked server
          and database names and backup paths. It holds no passwords and
          no table data. Remove anything you do not want to share.
   ===================================================================== */
SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET LOCK_TIMEOUT 5000;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

IF OBJECT_ID('tempdb..#probe') IS NOT NULL DROP TABLE #probe;
CREATE TABLE #probe (
    id            int IDENTITY(1,1) PRIMARY KEY,
    section       nvarchar(40)  NOT NULL,
    probe         nvarchar(80)  NOT NULL,
    sql_text      nvarchar(max) NOT NULL,
    ok            bit           NULL,
    error_number  int           NULL,
    message       nvarchar(2048) NULL,
    value         nvarchar(max) NULL,
    ms            int           NULL
);

/* Every sql_text must set @v (nvarchar(max)). */
INSERT #probe (section, probe, sql_text) VALUES
/* ---------- 1. Who and what ---------- */
(N'1 identity', N'engine_edition',      N'SET @v = CONVERT(nvarchar(20), SERVERPROPERTY(''EngineEdition''));'),
(N'1 identity', N'edition',             N'SET @v = CONVERT(nvarchar(200), SERVERPROPERTY(''Edition''));'),
(N'1 identity', N'product_version',     N'SET @v = CONVERT(nvarchar(50), SERVERPROPERTY(''ProductVersion'')) + N'' / '' + ISNULL(CONVERT(nvarchar(50), SERVERPROPERTY(''ProductUpdateLevel'')), N''-'');'),
(N'1 identity', N'version_string',      N'SET @v = LEFT(REPLACE(REPLACE(@@VERSION, CHAR(10), N'' ''), CHAR(13), N'' ''), 300);'),
(N'1 identity', N'server_props',        N'SET @v = (SELECT CONVERT(nvarchar(256), SERVERPROPERTY(''ServerName'')) AS server_name, CONVERT(nvarchar(256), SERVERPROPERTY(''MachineName'')) AS machine_name, CONVERT(nvarchar(256), SERVERPROPERTY(''ComputerNamePhysicalNetBIOS'')) AS physical_netbios, CONVERT(nvarchar(128), SERVERPROPERTY(''Collation'')) AS collation, CONVERT(int, SERVERPROPERTY(''IsClustered'')) AS is_clustered, CONVERT(int, SERVERPROPERTY(''IsHadrEnabled'')) AS is_hadr_enabled, CONVERT(nvarchar(512), SERVERPROPERTY(''InstanceDefaultDataPath'')) AS default_data_path, CONVERT(nvarchar(512), SERVERPROPERTY(''InstanceDefaultBackupPath'')) AS default_backup_path FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'1 identity', N'login',               N'SET @v = SUSER_SNAME() + N'' | original='' + ORIGINAL_LOGIN() + N'' | db_user='' + USER_NAME();'),
(N'1 identity', N'is_sysadmin',         N'SET @v = CONVERT(nvarchar(5), IS_SRVROLEMEMBER(''sysadmin''));'),
(N'1 identity', N'server_roles',        N'SET @v = STUFF((SELECT N'','' + r.name FROM sys.server_role_members m JOIN sys.server_principals r ON r.principal_id = m.role_principal_id JOIN sys.server_principals p ON p.principal_id = m.member_principal_id WHERE p.sid = SUSER_SID() FOR XML PATH(N'''')), 1, 1, N'''');'),
(N'1 identity', N'server_permissions',  N'SET @v = (SELECT HAS_PERMS_BY_NAME(NULL, NULL, ''VIEW SERVER STATE'') AS view_server_state, HAS_PERMS_BY_NAME(NULL, NULL, ''VIEW ANY DEFINITION'') AS view_any_definition, HAS_PERMS_BY_NAME(NULL, NULL, ''VIEW ANY DATABASE'') AS view_any_database, HAS_PERMS_BY_NAME(NULL, NULL, ''ALTER TRACE'') AS alter_trace, HAS_DBACCESS(''msdb'') AS msdb_access FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'1 identity', N'my_connection',       N'SET @v = (SELECT c.net_transport, c.protocol_type, c.auth_scheme, c.encrypt_option, c.local_tcp_port, s.program_name FROM sys.dm_exec_connections c JOIN sys.dm_exec_sessions s ON s.session_id = c.session_id WHERE c.session_id = @@SPID FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),

/* ---------- 2. Managed Instance resources ---------- */
(N'2 mi resources', N'server_resource_stats_latest', N'SET @v = (SELECT TOP (1) * FROM master.sys.server_resource_stats ORDER BY end_time DESC FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'server_resource_stats_24h',    N'SET @v = (SELECT COUNT(*) AS samples, MIN(start_time) AS from_utc, MAX(end_time) AS to_utc, AVG(avg_cpu_percent) AS avg_cpu, MAX(avg_cpu_percent) AS max_cpu, MAX(storage_space_used_mb) AS storage_used_mb, MAX(reserved_storage_mb) AS reserved_storage_mb, SUM(CONVERT(bigint, io_requests)) AS io_requests, SUM(CONVERT(bigint, io_bytes_read)) AS io_bytes_read, SUM(CONVERT(bigint, io_bytes_written)) AS io_bytes_written FROM master.sys.server_resource_stats WHERE end_time > DATEADD(HOUR, -24, SYSUTCDATETIME()) FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'instance_resource_governance', N'SET @v = (SELECT * FROM sys.dm_instance_resource_governance FOR JSON PATH);'),
(N'2 mi resources', N'user_db_resource_governance',  N'SET @v = (SELECT TOP (50) * FROM sys.dm_user_db_resource_governance FOR JSON PATH);'),
(N'2 mi resources', N'os_job_object',                N'SET @v = (SELECT * FROM sys.dm_os_job_object FOR JSON PATH);'),
(N'2 mi resources', N'os_sys_info',                  N'SET @v = (SELECT cpu_count, hyperthread_ratio, scheduler_count, max_workers_count, physical_memory_kb, committed_kb, committed_target_kb, virtual_machine_type_desc, sql_memory_model_desc, sqlserver_start_time FROM sys.dm_os_sys_info FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'os_sys_memory',                N'SET @v = (SELECT total_physical_memory_kb, available_physical_memory_kb, system_memory_state_desc FROM sys.dm_os_sys_memory FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'os_process_memory',            N'SET @v = (SELECT physical_memory_in_use_kb, locked_page_allocations_kb, memory_utilization_percentage, process_physical_memory_low, process_virtual_memory_low FROM sys.dm_os_process_memory FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'workers_now',                  N'SET @v = (SELECT COUNT(*) AS workers, (SELECT COUNT(*) FROM sys.dm_exec_sessions) AS sessions, (SELECT COUNT(*) FROM sys.dm_exec_sessions WHERE is_user_process = 1) AS user_sessions FROM sys.dm_os_workers FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'2 mi resources', N'out_of_memory_events',         N'SET @v = (SELECT TOP (10) * FROM sys.dm_os_out_of_memory_events ORDER BY event_time DESC FOR JSON PATH);'),

/* ---------- 3. Constructs our scripts use (does MI allow them?) ---------- */
(N'3 constructs', N'xp_fixeddrives',          N'DECLARE @t TABLE (drive nvarchar(10), mb_free bigint); INSERT @t EXEC master.dbo.xp_fixeddrives; SET @v = (SELECT * FROM @t FOR JSON PATH);'),
(N'3 constructs', N'xp_instance_regread',     N'DECLARE @r nvarchar(512); EXEC master.dbo.xp_instance_regread N''HKEY_LOCAL_MACHINE'', N''Software\Microsoft\MSSQLServer\MSSQLServer'', N''BackupDirectory'', @r OUTPUT; SET @v = ISNULL(@r, N''(null)'');'),
(N'3 constructs', N'xp_regread_timezone',     N'DECLARE @r nvarchar(512); EXEC master.dbo.xp_regread N''HKEY_LOCAL_MACHINE'', N''SYSTEM\CurrentControlSet\Control\TimeZoneInformation'', N''TimeZoneKeyName'', @r OUTPUT; SET @v = ISNULL(@r, N''(null)'');'),
(N'3 constructs', N'xp_regread_installed',    N'DECLARE @t TABLE (item nvarchar(256), value nvarchar(256), data nvarchar(512)); INSERT @t EXEC master.sys.xp_regread N''HKEY_LOCAL_MACHINE'', N''SOFTWARE\Microsoft\Microsoft SQL Server'', N''InstalledInstances''; SET @v = (SELECT * FROM @t FOR JSON PATH);'),
(N'3 constructs', N'xp_msver',                N'DECLARE @t TABLE ([Index] int, Name nvarchar(128), Internal_Value int, Character_Value nvarchar(512)); INSERT @t EXEC master.dbo.xp_msver; SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' rows; '' + ISNULL((SELECT Name + N''='' + ISNULL(Character_Value, N'''') + N''; '' FROM @t WHERE Name IN (N''ProcessorCount'', N''PhysicalMemory'', N''WindowsVersion'') FOR XML PATH(N'''')), N'''');'),
(N'3 constructs', N'sp_readerrorlog',         N'DECLARE @t TABLE (LogDate datetime, ProcessInfo nvarchar(100), [Text] nvarchar(max)); INSERT @t EXEC master.dbo.sp_readerrorlog 0, 1, N''Microsoft SQL Server''; SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' rows; first='' + ISNULL(CONVERT(nvarchar(30), (SELECT MIN(LogDate) FROM @t), 126), N''-'');'),
(N'3 constructs', N'xp_readerrorlog',         N'DECLARE @t TABLE (LogDate datetime, ProcessInfo nvarchar(100), [Text] nvarchar(max)); INSERT @t EXEC master.dbo.xp_readerrorlog 0, 1, N''Server process ID''; SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' rows'';'),
(N'3 constructs', N'sp_enumerrorlogs',        N'DECLARE @t TABLE (ArchiveNo int, [Date] nvarchar(40), LogFileSizeByte bigint); INSERT @t EXEC master.dbo.sp_enumerrorlogs; SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' logs; total bytes='' + CONVERT(nvarchar(30), (SELECT SUM(LogFileSizeByte) FROM @t));'),
(N'3 constructs', N'dm_server_services',      N'SET @v = (SELECT servicename, startup_type_desc, status_desc, service_account, is_clustered, instant_file_initialization_enabled FROM sys.dm_server_services FOR JSON PATH);'),
(N'3 constructs', N'dm_server_registry',      N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.dm_server_registry)) + N'' rows'';'),
(N'3 constructs', N'dm_os_volume_stats',      N'SET @v = (SELECT DISTINCT vs.volume_mount_point, vs.file_system_type, vs.total_bytes / 1048576 AS total_mb, vs.available_bytes / 1048576 AS free_mb FROM sys.master_files mf CROSS APPLY sys.dm_os_volume_stats(mf.database_id, mf.file_id) vs FOR JSON PATH);'),
(N'3 constructs', N'dm_os_enumerate_fixed_drives', N'SET @v = (SELECT * FROM sys.dm_os_enumerate_fixed_drives FOR JSON PATH);'),
(N'3 constructs', N'dm_os_host_info',         N'SET @v = (SELECT * FROM sys.dm_os_host_info FOR JSON PATH);'),
(N'3 constructs', N'dm_os_windows_info',      N'SET @v = (SELECT * FROM sys.dm_os_windows_info FOR JSON PATH);'),
(N'3 constructs', N'dm_os_cluster_nodes',     N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.dm_os_cluster_nodes)) + N'' rows'';'),
(N'3 constructs', N'dbcc_tracestatus',        N'DECLARE @t TABLE (TraceFlag int, Status int, Global int, Session int); INSERT @t EXEC (N''DBCC TRACESTATUS(-1) WITH NO_INFOMSGS''); SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' flags: '' + ISNULL(STUFF((SELECT N'','' + CONVERT(nvarchar(10), TraceFlag) FROM @t ORDER BY TraceFlag FOR XML PATH(N'''')), 1, 1, N''''), N'''');'),
(N'3 constructs', N'dbcc_sqlperf_logspace',   N'DECLARE @t TABLE (db sysname, log_mb float, used_pct float, status int); INSERT @t EXEC (N''DBCC SQLPERF(LOGSPACE) WITH NO_INFOMSGS''); SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM @t)) + N'' dbs; max used %='' + CONVERT(nvarchar(20), (SELECT MAX(used_pct) FROM @t));'),
(N'3 constructs', N'default_trace',           N'SET @v = (SELECT id, status, path, max_size, max_files, is_rollover, is_default FROM sys.traces WHERE is_default = 1 FOR JSON PATH);'),
(N'3 constructs', N'default_trace_read',      N'DECLARE @p nvarchar(260) = (SELECT path FROM sys.traces WHERE is_default = 1); IF @p IS NULL SET @v = N''no default trace path''; ELSE SET @v = N''read ok, first EventClass='' + ISNULL(CONVERT(nvarchar(10), (SELECT TOP (1) EventClass FROM sys.fn_trace_gettable(@p, 1))), N''(none)'');'),
(N'3 constructs', N'sp_configure_list',       N'SET @v = (SELECT name, CONVERT(nvarchar(50), value_in_use) AS in_use FROM sys.configurations WHERE name IN (N''max server memory (MB)'', N''min server memory (MB)'', N''max degree of parallelism'', N''cost threshold for parallelism'', N''optimize for ad hoc workloads'', N''backup compression default'', N''backup checksum default'', N''remote admin connections'', N''remote access'', N''scan for startup procs'', N''xp_cmdshell'', N''show advanced options'', N''clr enabled'', N''Agent XPs'', N''Database Mail XPs'', N''Ole Automation Procedures'', N''contained database authentication'', N''cross db ownership chaining'', N''max worker threads'') ORDER BY name FOR JSON PATH);'),
(N'3 constructs', N'dm_os_performance_counters', N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.dm_os_performance_counters)) + N'' rows; PLE='' + ISNULL(CONVERT(nvarchar(20), (SELECT TOP (1) cntr_value FROM sys.dm_os_performance_counters WHERE counter_name = N''Page life expectancy'' AND object_name LIKE N''%Buffer Manager%'')), N''-'');'),
(N'3 constructs', N'dm_os_ring_buffers',      N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.dm_os_ring_buffers WHERE ring_buffer_type = N''RING_BUFFER_SCHEDULER_MONITOR'')) + N'' scheduler-monitor rows'';'),
(N'3 constructs', N'dm_server_memory_dumps',  N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.dm_server_memory_dumps)) + N'' dumps'';'),
(N'3 constructs', N'dm_xe_sessions',          N'SET @v = STUFF((SELECT N'','' + name FROM sys.dm_xe_sessions ORDER BY name FOR XML PATH(N'''')), 1, 1, N'''');'),
(N'3 constructs', N'server_audits',           N'SET @v = (SELECT name, type_desc, is_state_enabled FROM sys.server_audits FOR JSON PATH);'),
(N'3 constructs', N'linked_servers',          N'SET @v = (SELECT name, product, provider, is_rpc_out_enabled FROM sys.servers WHERE is_linked = 1 FOR JSON PATH);'),
(N'3 constructs', N'credentials',             N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM sys.credentials)) + N'' credentials'';'),

/* ---------- 4. msdb and Agent ---------- */
(N'4 msdb', N'backupset_7d_by_type',   N'SET @v = (SELECT type, COUNT(*) AS backups, MAX(backup_finish_date) AS latest, SUM(CONVERT(int, is_copy_only)) AS copy_only, COUNT(DISTINCT database_name) AS db_names, MIN(LEFT(database_name, 40)) AS sample_db_name FROM msdb.dbo.backupset WHERE backup_finish_date > DATEADD(DAY, -7, GETDATE()) GROUP BY type FOR JSON PATH);'),
(N'4 msdb', N'backupset_name_match',   N'SET @v = (SELECT COUNT(*) AS user_dbs, SUM(x.by_name) AS dbs_with_backup_by_name, SUM(x.by_guid) AS dbs_with_backup_by_guid FROM (SELECT CASE WHEN EXISTS (SELECT 1 FROM msdb.dbo.backupset b WHERE b.database_name = d.name AND b.backup_finish_date > DATEADD(DAY, -7, GETDATE())) THEN 1 ELSE 0 END AS by_name, CASE WHEN EXISTS (SELECT 1 FROM msdb.dbo.backupset b WHERE b.database_guid = drs.database_guid AND b.backup_finish_date > DATEADD(DAY, -7, GETDATE())) THEN 1 ELSE 0 END AS by_guid FROM sys.databases d JOIN sys.database_recovery_status drs ON drs.database_id = d.database_id WHERE d.database_id > 4) x FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'4 msdb', N'backupmediafamily_sample', N'SET @v = (SELECT TOP (3) LEFT(f.physical_device_name, 120) AS device, f.device_type FROM msdb.dbo.backupmediafamily f JOIN msdb.dbo.backupset b ON b.media_set_id = f.media_set_id ORDER BY b.backup_finish_date DESC FOR JSON PATH);'),
(N'4 msdb', N'agent_jobs',             N'SET @v = (SELECT COUNT(*) AS jobs, SUM(CONVERT(int, enabled)) AS enabled FROM msdb.dbo.sysjobs FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'4 msdb', N'agent_job_failures_7d',  N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM msdb.dbo.sysjobhistory WHERE run_status = 0 AND step_id = 0 AND run_date >= CONVERT(int, CONVERT(char(8), DATEADD(DAY, -7, GETDATE()), 112)))) + N'' failed job runs'';'),
(N'4 msdb', N'agent_alerts',           N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM msdb.dbo.sysalerts)) + N'' alerts'';'),
(N'4 msdb', N'agent_operators',        N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM msdb.dbo.sysoperators)) + N'' operators'';'),
(N'4 msdb', N'agent_proxies',          N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM msdb.dbo.sysproxies)) + N'' proxies'';'),
(N'4 msdb', N'dbmail_profiles',        N'SET @v = CONVERT(nvarchar(20), (SELECT COUNT(*) FROM msdb.dbo.sysmail_profile)) + N'' profiles'';'),

/* ---------- 5. HA / DR ---------- */
(N'5 hadr', N'availability_groups',     N'SET @v = (SELECT name, CONVERT(nvarchar(60), SERVERPROPERTY(''IsHadrEnabled'')) AS hadr FROM sys.availability_groups FOR JSON PATH);'),
(N'5 hadr', N'hadr_replica_states',     N'SET @v = (SELECT TOP (20) replica_id, role_desc, connected_state_desc, synchronization_health_desc FROM sys.dm_hadr_availability_replica_states FOR JSON PATH);'),
(N'5 hadr', N'hadr_db_replica_states',  N'SET @v = (SELECT TOP (50) DB_NAME(database_id) AS db, is_local, synchronization_state_desc, log_send_queue_size, redo_queue_size, last_commit_time FROM sys.dm_hadr_database_replica_states FOR JSON PATH);'),
(N'5 hadr', N'geo_replication_links',   N'SET @v = (SELECT TOP (20) * FROM sys.dm_geo_replication_link_status FOR JSON PATH);'),
(N'5 hadr', N'hadr_fabric_replica',     N'SET @v = (SELECT TOP (20) * FROM sys.dm_hadr_fabric_replica_states FOR JSON PATH);'),

/* ---------- 6. Gaps: what can hurt an MI ---------- */
(N'6 gaps', N'waits_mi_specific',    N'SET @v = (SELECT wait_type, waiting_tasks_count, wait_time_ms, max_wait_time_ms FROM sys.dm_os_wait_stats WHERE wait_type IN (N''INSTANCE_LOG_RATE_GOVERNOR'', N''POOL_LOG_RATE_GOVERNOR'', N''LOG_RATE_GOVERNOR'', N''HADR_THROTTLE_LOG_RATE_GOVERNOR'', N''IO_QUEUE_LIMIT'', N''RBIO_RG_STORAGE'', N''RBIO_RG_LOCALDESTAGE'', N''RBIO_RG_DESTAGE'', N''RBIO_RG_REPLICA'', N''RBIO_RG_GEOREPLICA'', N''WRITELOG'', N''PAGEIOLATCH_SH'', N''PAGEIOLATCH_EX'', N''RESOURCE_SEMAPHORE'', N''THREADPOOL'', N''HADR_SYNC_COMMIT'', N''SOS_SCHEDULER_YIELD'') AND waiting_tasks_count > 0 ORDER BY wait_time_ms DESC FOR JSON PATH);'),
(N'6 gaps', N'waits_top15',          N'SET @v = (SELECT TOP (15) wait_type, waiting_tasks_count, wait_time_ms, signal_wait_time_ms FROM sys.dm_os_wait_stats WHERE wait_type NOT LIKE N''SLEEP%'' AND wait_type NOT LIKE N''%IDLE%'' AND wait_type NOT LIKE N''%QUEUE%'' AND wait_type NOT LIKE N''XE_%'' AND wait_type NOT LIKE N''BROKER_%'' AND wait_type NOT LIKE N''HADR_FILESTREAM%'' AND wait_type NOT IN (N''WAITFOR'', N''DIRTY_PAGE_POLL'', N''SQLTRACE_INCREMENTAL_FLUSH_SLEEP'', N''CHECKPOINT_QUEUE'', N''LAZYWRITER_SLEEP'', N''SP_SERVER_DIAGNOSTICS_SLEEP'', N''HADR_WORK_QUEUE'', N''HADR_TIMER_TASK'', N''HADR_CLUSAPI_CALL'', N''PWAIT_EXTENSIBILITY_CLEANUP_TASK'', N''VDI_CLIENT_OTHER'', N''PARALLEL_REDO_WORKER_WAIT_WORK'', N''PARALLEL_REDO_DRAIN_WORKER'') ORDER BY wait_time_ms DESC FOR JSON PATH);'),
(N'6 gaps', N'tempdb_files',         N'SET @v = (SELECT type_desc, COUNT(*) AS files, SUM(CONVERT(bigint, size)) / 128 AS size_mb, MAX(max_size) AS max_size_pages, MAX(growth) AS growth FROM tempdb.sys.database_files GROUP BY type_desc FOR JSON PATH);'),
(N'6 gaps', N'tempdb_usage',         N'SET @v = (SELECT SUM(unallocated_extent_page_count) / 128 AS free_mb, SUM(user_object_reserved_page_count) / 128 AS user_obj_mb, SUM(internal_object_reserved_page_count) / 128 AS internal_obj_mb, SUM(version_store_reserved_page_count) / 128 AS version_store_mb FROM tempdb.sys.dm_db_file_space_usage FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'6 gaps', N'tempdb_log',           N'SET @v = (SELECT total_log_size_in_bytes / 1048576 AS log_mb, used_log_space_in_percent AS used_pct FROM tempdb.sys.dm_db_log_space_usage FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);'),
(N'6 gaps', N'databases',            N'SET @v = (SELECT TOP (100) name, state_desc, recovery_model_desc, compatibility_level, log_reuse_wait_desc, is_encrypted, page_verify_option_desc, is_auto_shrink_on, is_read_committed_snapshot_on, snapshot_isolation_state_desc, is_query_store_on, user_access_desc FROM sys.databases ORDER BY database_id FOR JSON PATH);'),
(N'6 gaps', N'data_and_log_files',   N'SET @v = (SELECT TOP (300) DB_NAME(database_id) AS db, type_desc, CONVERT(bigint, size) / 128 AS size_mb, CASE max_size WHEN -1 THEN -1 ELSE CONVERT(bigint, max_size) / 128 END AS max_mb, CASE WHEN is_percent_growth = 1 THEN CONVERT(nvarchar(10), growth) + N''%'' ELSE CONVERT(nvarchar(20), CONVERT(bigint, growth) / 128) + N''MB'' END AS growth, LEFT(physical_name, 3) AS path_head FROM sys.master_files WHERE database_id > 4 OR database_id = 2 ORDER BY database_id, file_id FOR JSON PATH);'),
(N'6 gaps', N'file_io_latency',      N'SET @v = (SELECT TOP (300) DB_NAME(s.database_id) AS db, mf.type_desc, CONVERT(bigint, mf.size) / 128 AS size_mb, s.num_of_reads, s.num_of_writes, CASE WHEN s.num_of_reads = 0 THEN 0 ELSE s.io_stall_read_ms / s.num_of_reads END AS avg_read_ms, CASE WHEN s.num_of_writes = 0 THEN 0 ELSE s.io_stall_write_ms / s.num_of_writes END AS avg_write_ms, s.io_stall_queued_read_ms, s.io_stall_queued_write_ms FROM sys.dm_io_virtual_file_stats(NULL, NULL) s JOIN sys.master_files mf ON mf.database_id = s.database_id AND mf.file_id = s.file_id ORDER BY s.io_stall DESC FOR JSON PATH);'),
(N'6 gaps', N'encryption_keys',      N'SET @v = (SELECT DB_NAME(database_id) AS db, encryption_state, encryptor_type, key_algorithm, key_length FROM sys.dm_database_encryption_keys FOR JSON PATH);'),
(N'6 gaps', N'connections_by_port',  N'SET @v = (SELECT local_tcp_port, net_transport, COUNT(*) AS connections FROM sys.dm_exec_connections GROUP BY local_tcp_port, net_transport FOR JSON PATH);'),
(N'6 gaps', N'memory_clerks_top5',   N'SET @v = (SELECT TOP (5) type, SUM(pages_kb) / 1024 AS mb FROM sys.dm_os_memory_clerks GROUP BY type ORDER BY SUM(pages_kb) DESC FOR JSON PATH);'),
(N'6 gaps', N'resource_semaphores',  N'SET @v = (SELECT pool_id, target_memory_kb, available_memory_kb, granted_memory_kb, grantee_count, waiter_count FROM sys.dm_exec_query_resource_semaphores FOR JSON PATH);'),
(N'6 gaps', N'resource_pools',       N'SET @v = (SELECT name, max_cpu_percent, max_memory_percent, max_iops_per_volume FROM sys.resource_governor_resource_pools FOR JSON PATH);');

/* ---------- run every probe ---------- */
DECLARE @id int, @sql nvarchar(max), @v nvarchar(max), @t0 datetime2(3);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT id, sql_text FROM #probe ORDER BY id;
OPEN c;
FETCH NEXT FROM c INTO @id, @sql;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @v = NULL; SET @t0 = SYSDATETIME();
    BEGIN TRY
        EXEC sys.sp_executesql @sql, N'@v nvarchar(max) OUTPUT', @v = @v OUTPUT;
        UPDATE #probe SET ok = 1, value = ISNULL(@v, N'(no rows)'), ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME()) WHERE id = @id;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        UPDATE #probe SET ok = 0, error_number = ERROR_NUMBER(), message = LEFT(ERROR_MESSAGE(), 2048), ms = DATEDIFF(MILLISECOND, @t0, SYSDATETIME()) WHERE id = @id;
    END CATCH;
    FETCH NEXT FROM c INTO @id, @sql;
END;
CLOSE c; DEALLOCATE c;

SELECT id, section, probe, ok, error_number,
       REPLACE(REPLACE(REPLACE(message, CHAR(9), N' '), CHAR(10), N' '), CHAR(13), N' ') AS message,
       REPLACE(REPLACE(REPLACE(value,   CHAR(9), N' '), CHAR(10), N' '), CHAR(13), N' ') AS value,
       ms
FROM #probe ORDER BY id;

DROP TABLE #probe;
