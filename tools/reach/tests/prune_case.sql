-- tools/reach/tests/prune_case.sql
-- 古い版の片付け（sql/prune_builds.sql）を確かめる版の並び。2026-12-09 の人の判断（#163）。
-- apps/api の SampleDataIntegrationTest が、このファイル → prune_builds.sql → prune_case_assert.sql → prune_builds.sql →
-- prune_case_rollback_assert.sql → prune_builds.sql → prune_case_no_active_assert.sql をつないで、1つのトランザクションで流す
-- （最後に ROLLBACK）。
BEGIN;

-- 今ある版（サンプルデータ・ほかのテストの版）は、この確かめに関わらないよう FAILED にする（片付けでは「消す」になる）
UPDATE reach.build SET status = 'FAILED';

INSERT INTO reach.build (version, status, created_at, activated_at) VALUES
  ('t.retired.old',  'RETIRED',  '2024-11-01 00:00+09', '2025-01-01 00:00+09'),  -- 2つ前に使っていた版：消す
  ('t.retired.prev', 'RETIRED',  '2025-11-01 00:00+09', '2025-12-01 00:00+09'),  -- 直前まで使っていた版：切り戻し先
  ('t.active',       'ACTIVE',   '2026-05-15 00:00+09', '2026-06-01 00:00+09'),  -- 使っている版
  ('t.ready.unused', 'READY',    '2026-05-01 00:00+09', NULL),                   -- 使わなかった版：消す
  ('t.ready.next',   'READY',    '2026-07-01 00:00+09', NULL),                   -- 使い始めたあとに作った版：次に使う
  ('t.building',     'BUILDING', '2025-01-01 00:00+09', NULL),                   -- 作っている途中：残す
  ('t.failed',       'FAILED',   '2026-05-20 00:00+09', NULL);                   -- 失敗した版：消す
