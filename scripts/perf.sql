/*
perf.sql - quick SQL Server performance triage                    SQLDBA.ORG
------------------------------------------------------------------------------
Read-only. Usually takes about a second, longer when the server is short of query memory. Tested on SQL Server 2017, 2022 and 2025.
Needs VIEW SERVER STATE.

Result sets, in order:
  1. Summary      - CPU, worker threads, queues, MAXDOP, plan cache age, and a verdict
  2. Waits        - top waits since startup, with the signal (CPU queue) share
  3. CPU history  - SQL Server and other CPU per minute, last 60 minutes
  4. Top queries  - top 10 by CPU and top 10 by logical reads, grouped by query_hash
                    so the same query sent as ad hoc text adds up to one row
  5. Blocking now - head blockers first, including sleeping sessions holding locks
  6. Lock waits   - tables and indexes with the most lock waits since the index was last
                    loaded into the metadata cache (for a busy table: since startup)

How to read it:
  - "Tasks waiting for a worker" above 0 means THREADPOOL: the server ran out of
    worker threads. Find what holds them (often many parallel queries or blocking)
    before raising max worker threads.
  - "Signal wait %" above about 20-25 means tasks queue for CPU (a rule of
    thumb, not a Microsoft limit).
  - One query with a large "% of cached CPU" is the first thing to tune.
  - "CPU per elapsed" above 1 means the query runs in parallel.
  - A young plan cache (few minutes) means plans are churning: the top queries
    cover only that window, and compiles cost CPU too.
*/
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;   /* the XML read in section 3 needs it; sqlcmd starts with it OFF */
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SET LOCK_TIMEOUT 5000;

DECLARE @TopN int = 10;

/* ---------- 1. Summary ---------- */
DECLARE @cpu_count int, @max_workers int, @started datetime, @ms_ticks bigint;
SELECT @cpu_count = cpu_count, @max_workers = max_workers_count,
       @started = sqlserver_start_time, @ms_ticks = ms_ticks
FROM sys.dm_os_sys_info;

DECLARE @schedulers int, @workers_now int, @runnable int, @pending int;
SELECT @schedulers  = COUNT(*),
       @workers_now = SUM(current_workers_count),
       @runnable    = SUM(runnable_tasks_count),
       @pending     = SUM(work_queue_count)
FROM sys.dm_os_schedulers
WHERE status = N'VISIBLE ONLINE';

DECLARE @mem_waiters int;
SELECT @mem_waiters = ISNULL(SUM(waiter_count), 0) FROM sys.dm_exec_query_resource_semaphores;
IF @mem_waiters > 0
    RAISERROR(N'%d queries are waiting for a memory grant (RESOURCE_SEMAPHORE). The later parts of this script can queue behind them.', 0, 1, @mem_waiters) WITH NOWAIT;

DECLARE @oldest_plan datetime, @plans int, @plans_10min int;
SELECT @oldest_plan = MIN(creation_time),
       @plans       = COUNT(*),
       @plans_10min = SUM(CASE WHEN creation_time > DATEADD(MINUTE, -10, GETDATE()) THEN 1 ELSE 0 END)
FROM sys.dm_exec_query_stats;

SELECT
    'Summary'                                                     AS [Result],
    CASE
        WHEN @pending > 0
            THEN 'Tasks are waiting for a worker thread (THREADPOOL). The server is out of workers.'
        WHEN @workers_now >= 0.9 * @max_workers
            THEN 'Worker threads are above 90% of the maximum.'
        WHEN @runnable > @schedulers
            THEN 'More tasks are waiting for CPU than there are schedulers. CPU pressure.'
        WHEN @mem_waiters > 0
            THEN 'Queries are waiting for a memory grant (RESOURCE_SEMAPHORE).'
        ELSE 'No worker, CPU or memory-grant queue right now.'
    END                                                           AS [Verdict now],
    @@SERVERNAME                                                  AS [Server],
    CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(30))        AS [Version],
    CAST(SERVERPROPERTY('Edition') AS nvarchar(60))               AS [Edition],
    @cpu_count                                                    AS [Logical CPUs],
    @schedulers                                                   AS [Online schedulers],
    @max_workers                                                  AS [Max worker threads],
    @workers_now                                                  AS [Worker threads now],
    CAST(100.0 * @workers_now / NULLIF(@max_workers, 0) AS decimal(5, 1)) AS [Workers used %],
    @pending                                                      AS [Tasks waiting for a worker],
    @runnable                                                     AS [Tasks waiting for CPU],
    @mem_waiters                                                  AS [Queries waiting for memory],
    (SELECT CAST(value_in_use AS int) FROM sys.configurations
      WHERE name = N'max degree of parallelism')                  AS [Server MAXDOP],
    (SELECT CAST(value_in_use AS int) FROM sys.configurations
      WHERE name = N'cost threshold for parallelism')             AS [Cost threshold],
    (SELECT CAST(value_in_use AS int) FROM sys.configurations
      WHERE name = N'max worker threads')                         AS [Max worker threads setting (0 = auto)],
    @started                                                      AS [Started],
    DATEDIFF(MINUTE, @oldest_plan, GETDATE())                     AS [Oldest cached plan, minutes],
    @plans                                                        AS [Cached statements],
    CAST(100.0 * @plans_10min / NULLIF(@plans, 0) AS decimal(5, 1)) AS [Cached in last 10 min %];

/* ---------- 2. Waits since startup ---------- */
;WITH w AS (
    SELECT wait_type, waiting_tasks_count, wait_time_ms, signal_wait_time_ms
    FROM sys.dm_os_wait_stats
    WHERE wait_time_ms > 0
      AND wait_type NOT IN (
        N'BROKER_EVENTHANDLER', N'BROKER_RECEIVE_WAITFOR', N'BROKER_TASK_STOP', N'BROKER_TO_FLUSH',
        N'BROKER_TRANSMITTER', N'CHECKPOINT_QUEUE', N'CHKPT', N'CLR_AUTO_EVENT', N'CLR_MANUAL_EVENT',
        N'CLR_SEMAPHORE', N'DBMIRROR_DBM_EVENT', N'DBMIRROR_EVENTS_QUEUE', N'DBMIRROR_WORKER_QUEUE',
        N'DBMIRRORING_CMD', N'DIRTY_PAGE_POLL', N'DISPATCHER_QUEUE_SEMAPHORE', N'EXECSYNC', N'FSAGENT',
        N'FT_IFTS_SCHEDULER_IDLE_WAIT', N'FT_IFTSHC_MUTEX', N'HADR_CLUSAPI_CALL',
        N'HADR_FILESTREAM_IOMGR_IOCOMPLETION', N'HADR_LOGCAPTURE_WAIT', N'HADR_NOTIFICATION_DEQUEUE',
        N'HADR_TIMER_TASK', N'HADR_WORK_QUEUE', N'KSOURCE_WAKEUP', N'LAZYWRITER_SLEEP', N'LOGMGR_QUEUE',
        N'MEMORY_ALLOCATION_EXT', N'ONDEMAND_TASK_QUEUE', N'PARALLEL_REDO_DRAIN_WORKER',
        N'PARALLEL_REDO_LOG_CACHE', N'PREEMPTIVE_XE_DISPATCHER', N'PVS_PREALLOCATE', N'PARALLEL_REDO_TRAN_LIST', N'PARALLEL_REDO_WORKER_SYNC',
        N'PARALLEL_REDO_WORKER_WAIT_WORK', N'PREEMPTIVE_XE_GETTARGETSTATE',
        N'PWAIT_ALL_COMPONENTS_INITIALIZED', N'PWAIT_DIRECTLOGCONSUMER_GETNEXT',
        N'PWAIT_EXTENSIBILITY_CLEANUP_TASK', N'QDS_ASYNC_QUEUE',
        N'QDS_CLEANUP_STALE_QUERIES_TASK_MAIN_LOOP_SLEEP', N'QDS_PERSIST_TASK_MAIN_LOOP_SLEEP',
        N'QDS_SHUTDOWN_QUEUE', N'REDO_THREAD_PENDING_WORK', N'REQUEST_FOR_DEADLOCK_SEARCH',
        N'RESOURCE_QUEUE', N'SERVER_IDLE_CHECK', N'SLEEP_BPOOL_FLUSH', N'SLEEP_DBSTARTUP',
        N'SLEEP_DCOMSTARTUP', N'SLEEP_MASTERDBREADY', N'SLEEP_MASTERMDREADY', N'SLEEP_MASTERUPGRADED',
        N'SLEEP_MSDBSTARTUP', N'SLEEP_SYSTEMTASK', N'SLEEP_TASK', N'SLEEP_TEMPDBSTARTUP',
        N'SNI_HTTP_ACCEPT', N'SOS_WORK_DISPATCHER', N'SP_SERVER_DIAGNOSTICS_SLEEP',
        N'SQLTRACE_BUFFER_FLUSH', N'SQLTRACE_INCREMENTAL_FLUSH_SLEEP', N'SQLTRACE_WAIT_ENTRIES',
        N'VDI_CLIENT_OTHER', N'WAIT_FOR_RESULTS', N'WAITFOR', N'WAITFOR_TASKSHUTDOWN',
        N'WAIT_XTP_CKPT_CLOSE', N'WAIT_XTP_HOST_WAIT', N'WAIT_XTP_OFFLINE_CKPT_NEW_LOG',
        N'WAIT_XTP_RECOVERY', N'XE_DISPATCHER_JOIN', N'XE_DISPATCHER_WAIT', N'XE_LIVE_TARGET_TVF',
        N'XE_TIMER_EVENT')
)
SELECT TOP 15
    'Waits since startup'                                                     AS [Result],
    wait_type                                                                 AS [Wait type],
    CAST(wait_time_ms / 1000.0 AS decimal(18, 1))                             AS [Wait s],
    CAST(100.0 * wait_time_ms / SUM(wait_time_ms) OVER () AS decimal(5, 1))  AS [% of waits],
    waiting_tasks_count                                                       AS [Waits],
    CAST(1.0 * wait_time_ms / NULLIF(waiting_tasks_count, 0) AS decimal(18, 1)) AS [Avg wait ms],
    CAST(100.0 * signal_wait_time_ms / wait_time_ms AS decimal(5, 1))         AS [Signal %],
    CAST(100.0 * SUM(signal_wait_time_ms) OVER () / SUM(wait_time_ms) OVER () AS decimal(5, 1))
                                                                              AS [Signal wait % (waits counted here)]
FROM w
ORDER BY wait_time_ms DESC;

/* ---------- 3. CPU per minute, last 60 minutes ---------- */
SELECT TOP 60
    'CPU per minute'                                                         AS [Result],
    DATEADD(SECOND, -CAST((@ms_ticks - rb.[timestamp]) / 1000 AS int), GETDATE()) AS [Time],
    rb.sql_cpu                                                               AS [SQL Server CPU %],
    100 - rb.idle - rb.sql_cpu                                               AS [Other process CPU %]
FROM (
    SELECT x.[timestamp],
           x.rec.value('(./Record/SchedulerMonitorEvent/SystemHealth/ProcessUtilization)[1]', 'int') AS sql_cpu,
           x.rec.value('(./Record/SchedulerMonitorEvent/SystemHealth/SystemIdle)[1]', 'int')         AS idle
    FROM (
        SELECT [timestamp], CONVERT(xml, record) AS rec
        FROM sys.dm_os_ring_buffers
        WHERE ring_buffer_type = N'RING_BUFFER_SCHEDULER_MONITOR'
          AND record LIKE N'%<SystemHealth>%'
    ) AS x
) AS rb
ORDER BY rb.[timestamp] DESC;

/* ---------- 4. Top queries by CPU and by reads ---------- */
/* Read the plan cache DMV once; everything below works from the copy. */
IF OBJECT_ID('tempdb..#qs') IS NOT NULL DROP TABLE #qs;
SELECT query_hash, sql_handle, plan_handle, statement_start_offset, statement_end_offset,
       execution_count, total_worker_time, total_elapsed_time,
       total_logical_reads, total_logical_writes, creation_time, last_execution_time
INTO #qs
FROM sys.dm_exec_query_stats;

IF OBJECT_ID('tempdb..#h') IS NOT NULL DROP TABLE #h;
SELECT query_hash,
       SUM(execution_count)      AS execs,
       SUM(total_worker_time)    AS cpu_us,
       SUM(total_elapsed_time)   AS elapsed_us,
       SUM(total_logical_reads)  AS reads,
       SUM(total_logical_writes) AS writes,
       COUNT(*)                  AS entries,
       MIN(creation_time)        AS first_cached,
       MAX(last_execution_time)  AS last_run
INTO #h
FROM #qs
GROUP BY query_hash;

DECLARE @total_cpu float, @total_reads float;
SELECT @total_cpu = SUM(cpu_us), @total_reads = SUM(reads) FROM #h;

IF OBJECT_ID('tempdb..#top') IS NOT NULL DROP TABLE #top;
SELECT TOP (@TopN) CAST('Top queries by CPU' AS varchar(30)) AS cat, * INTO #top FROM #h ORDER BY cpu_us DESC;
INSERT #top SELECT TOP (@TopN) 'Top queries by reads', * FROM #h ORDER BY reads DESC;

;WITH rep AS (   /* the costliest cached copy of each top query stands for it */
    SELECT q.*, ROW_NUMBER() OVER (PARTITION BY q.query_hash ORDER BY q.total_worker_time DESC) AS rn
    FROM #qs AS q
    WHERE q.query_hash IN (SELECT query_hash FROM #top)
)
SELECT
    t.cat                                                                   AS [Result],
    CAST(100.0 * t.cpu_us / NULLIF(@total_cpu, 0) AS decimal(5, 1))         AS [% of cached CPU],
    CAST(100.0 * t.reads / NULLIF(@total_reads, 0) AS decimal(5, 1))        AS [% of cached reads],
    t.execs                                                                 AS [Executions],
    CAST(t.cpu_us / 1000000.0 AS decimal(18, 1))                            AS [CPU s],
    CAST(t.cpu_us / 1000.0 / NULLIF(t.execs, 0) AS decimal(18, 1))          AS [Avg CPU ms],
    CAST(t.elapsed_us / 1000.0 / NULLIF(t.execs, 0) AS decimal(18, 1))      AS [Avg elapsed ms],
    t.reads / NULLIF(t.execs, 0)                                            AS [Avg logical reads],
    t.reads                                                                 AS [Logical reads],
    t.writes                                                                AS [Logical writes],
    CAST(1.0 * t.cpu_us / NULLIF(t.elapsed_us, 0) AS decimal(9, 1))         AS [CPU per elapsed (above 1 = parallel)],
    t.entries                                                               AS [Cached copies (many = ad hoc churn)],
    t.first_cached                                                          AS [First cached],
    t.last_run                                                              AS [Last run],
    DB_NAME(COALESCE(st.dbid, CONVERT(int, pa.value)))                      AS [Database],
    OBJECT_NAME(st.objectid, st.dbid)                                       AS [Object],
    SUBSTRING(st.text, r.statement_start_offset / 2 + 1,
        (CASE WHEN r.statement_end_offset = -1 THEN DATALENGTH(st.text)
              ELSE r.statement_end_offset END - r.statement_start_offset) / 2 + 1)
                                                                            AS [Statement],
    t.query_hash                                                            AS [Query hash],
    qp.query_plan                                                           AS [Plan (whole batch)]
FROM #top AS t
JOIN rep AS r ON r.query_hash = t.query_hash AND r.rn = 1
OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) AS st
OUTER APPLY (SELECT value FROM sys.dm_exec_plan_attributes(r.plan_handle)
             WHERE attribute = N'dbid') AS pa
OUTER APPLY sys.dm_exec_query_plan(r.plan_handle) AS qp
ORDER BY t.cat, CASE WHEN t.cat = 'Top queries by CPU' THEN t.cpu_us ELSE t.reads END DESC;

/* ---------- 5. Blocking now ---------- */
IF OBJECT_ID('tempdb..#b') IS NOT NULL DROP TABLE #b;
SELECT session_id, blocking_session_id
INTO #b
FROM sys.dm_exec_requests
WHERE blocking_session_id <> 0;

IF NOT EXISTS (SELECT 1 FROM #b)
    SELECT 'Blocking now' AS [Result], 'No session is blocked right now.' AS [Note];
ELSE
    SELECT
        'Blocking now'                                                      AS [Result],
        CASE WHEN ISNULL(r.blocking_session_id, 0) = 0 THEN 'HEAD BLOCKER' ELSE 'blocked' END AS [Role],
        s.session_id                                                        AS [Session],
        NULLIF(r.blocking_session_id, 0)                                    AS [Blocked by],
        (SELECT COUNT(*) FROM #b WHERE #b.blocking_session_id = s.session_id) AS [Sessions it blocks],
        s.status                                                            AS [Status],
        (SELECT COUNT(*) FROM sys.dm_tran_session_transactions AS tst
          WHERE tst.session_id = s.session_id)                              AS [Open transactions],
        r.wait_type                                                         AS [Wait type],
        r.wait_time                                                         AS [Wait ms],
        r.wait_resource                                                     AS [Wait resource],
        DB_NAME(r.database_id)                                              AS [Database],
        s.login_name                                                        AS [Login],
        s.host_name                                                         AS [Host],
        s.program_name                                                      AS [Program],
        s.last_request_end_time                                             AS [Last request ended],
        CASE WHEN r.sql_handle IS NOT NULL
             THEN SUBSTRING(t.text, r.statement_start_offset / 2 + 1,
                  (CASE WHEN r.statement_end_offset = -1 THEN DATALENGTH(t.text)
                        ELSE r.statement_end_offset END - r.statement_start_offset) / 2 + 1)
             ELSE t.text END                                                AS [Statement (or last batch if sleeping)]
    FROM sys.dm_exec_sessions AS s
    LEFT JOIN sys.dm_exec_requests AS r ON r.session_id = s.session_id
    OUTER APPLY (SELECT TOP 1 c.most_recent_sql_handle FROM sys.dm_exec_connections AS c
                 WHERE c.session_id = s.session_id) AS c
    OUTER APPLY sys.dm_exec_sql_text(COALESCE(r.sql_handle, c.most_recent_sql_handle)) AS t
    WHERE s.session_id IN (SELECT session_id FROM #b)
       OR s.session_id IN (SELECT blocking_session_id FROM #b)
    ORDER BY CASE WHEN ISNULL(r.blocking_session_id, 0) = 0 THEN 0 ELSE 1 END, s.session_id;

/* ---------- 6. Lock waits per index since its metadata was cached ---------- */
/* One pass over every database; no per-database loop needed. */
BEGIN TRY
    SELECT TOP 20
        'Lock waits (since metadata was cached)'                                          AS [Result],
        DB_NAME(os.database_id)                                             AS [Database],
        OBJECT_SCHEMA_NAME(os.object_id, os.database_id)                    AS [Schema],
        OBJECT_NAME(os.object_id, os.database_id)                           AS [Table],
        os.index_id                                                         AS [Index id],
        SUM(os.row_lock_wait_count + os.page_lock_wait_count)               AS [Lock waits],
        SUM(os.row_lock_wait_in_ms + os.page_lock_wait_in_ms)               AS [Lock wait ms],
        SUM(os.row_lock_count + os.page_lock_count)                         AS [Locks taken],
        SUM(os.index_lock_promotion_count)                                  AS [Lock escalations]
    FROM sys.dm_db_index_operational_stats(NULL, NULL, NULL, NULL) AS os
    GROUP BY os.database_id, os.object_id, os.index_id
    HAVING SUM(os.row_lock_wait_count + os.page_lock_wait_count) > 10
    ORDER BY [Lock wait ms] DESC;
END TRY
BEGIN CATCH
    SELECT 'Lock waits (since metadata was cached)' AS [Result],
           'Could not read index operational stats: ' + ERROR_MESSAGE() AS [Note];
END CATCH;

DROP TABLE #qs, #h, #top, #b;
