-- tools/reach/tests/prune_case_rollback_assert.sql：prune_case_assert.sql（切り戻し）→ prune_builds.sql のあと（最後に ROLLBACK）
SELECT pg_temp.p_expect('切り戻したあとの片付け：切り戻す前に使っていた版を切り戻し先として残す',
    (SELECT string_agg(version || ':' || action, ',' ORDER BY version) FROM prune_plan WHERE version LIKE 't.%')
    = 't.active:keep_rollback,t.building:keep_building,t.failed:delete,t.ready.next:keep_next,'
      't.ready.unused:delete,t.retired.old:delete,t.retired.prev:keep_active');

-- 使っている版がないとき：何も消さない
UPDATE reach.build SET status = 'RETIRED' WHERE status = 'ACTIVE';
DROP TABLE prune_plan;
