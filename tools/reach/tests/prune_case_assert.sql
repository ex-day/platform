-- tools/reach/tests/prune_case_assert.sql：prune_case.sql → prune_builds.sql のあと
CREATE FUNCTION pg_temp.p_expect(label text, ok boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF ok IS NOT TRUE THEN RAISE EXCEPTION 'NG: %', label; END IF;
    RAISE NOTICE 'OK: %', label;
END $$;

SELECT pg_temp.p_expect('片付け：使っている版・切り戻し先の1つ・次に使う版・作っている途中を残し、ほかを消す',
    (SELECT string_agg(version || ':' || action, ',' ORDER BY version) FROM prune_plan WHERE version LIKE 't.%')
    = 't.active:keep_active,t.building:keep_building,t.failed:delete,t.ready.next:keep_next,'
      't.ready.unused:delete,t.retired.old:delete,t.retired.prev:keep_rollback');
SELECT pg_temp.p_expect('片付け：今あった版（FAILED にしたもの）は消す',
    NOT EXISTS (SELECT 1 FROM prune_plan WHERE version NOT LIKE 't.%' AND action <> 'delete'));

-- 切り戻したあと（直前の版を activate した）：切り戻し先は、切り戻す前に使っていた版になる
UPDATE reach.build SET status = 'RETIRED' WHERE version = 't.active';
UPDATE reach.build SET status = 'ACTIVE', activated_at = '2026-06-10 00:00+09' WHERE version = 't.retired.prev';
DROP TABLE prune_plan;
