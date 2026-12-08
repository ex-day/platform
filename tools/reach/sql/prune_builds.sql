-- tools/reach/sql/prune_builds.sql
-- 古い版の片付け：どの版を残し、どの版を消すかを決める（reach_build.py prune が流す。tools/reach/tests でも流す）。
--
-- 2026-12-09 の人の判断（#163）：
-- - 残す：使っている版（ACTIVE）と、切り戻し先の1つ（RETIRED のうち最後に使い始めた版。直前まで使っていた版）
-- - 消す：それより前の RETIRED、一度も使わなかった READY、FAILED
-- 版1つは歩きのグラフで約 0.9GB（メッシュ 5339）あり、場所の登録・変更のたびの歩きの作り直しも FAILED 以外の版の数だけ
-- 積まれるので、残す版を絞る。次に使う版を消さないよう、使っている版を使い始めたあとに作った READY と、作っている途中
-- （BUILDING）の版は残す。使っている版がないときは何も消さない（reach_build.py が止める）
CREATE TEMP TABLE prune_plan AS
WITH act AS (
  SELECT id, activated_at FROM reach.build WHERE status = 'ACTIVE'
), prev AS (
  SELECT id FROM reach.build WHERE status = 'RETIRED' ORDER BY activated_at DESC NULLS LAST, id DESC LIMIT 1
)
SELECT b.id, b.version, b.status, b.created_at, b.activated_at,
       CASE WHEN b.status = 'ACTIVE' THEN 'keep_active'
            WHEN b.id IN (SELECT id FROM prev) THEN 'keep_rollback'
            WHEN b.status = 'BUILDING' THEN 'keep_building'
            WHEN b.status = 'READY' AND b.created_at > (SELECT activated_at FROM act) THEN 'keep_next'
            WHEN NOT EXISTS (SELECT 1 FROM act) THEN 'keep_no_active'
            ELSE 'delete' END AS action
  FROM reach.build b;
