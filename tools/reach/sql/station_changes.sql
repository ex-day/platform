-- tools/reach/sql/station_changes.sql
-- 駅の増減：比べる版（reach.base_build_id。ふつうは使っている版）と作っている版（reach.build_id）のグラフにある駅
-- （路線ごとの reach.station）を比べる（駅の新設・廃止・名前の変更を人が確かめるため。2026-12-01 の人の判断、#163）。
-- reach_build.py が build_rail.sql のあとに流し、station_change をログに出す。tools/reach/tests でも流す。
--
-- 名前が変わった：同じ駅の場所・同じ路線で、比べる版の駅がなくなり、作っている版に名前の違う駅がある（DB V8。PR #181 のレビュー）。
-- 駅の場所ごと名前が変わった駅（まとまりの全部の路線の名前が変わり、駅の場所も新しくなったもの）は「なくなった」と「増えた」の組で出る。
CREATE TEMP TABLE station_change AS
WITH a AS (
  SELECT DISTINCT s.id, s.place_id, s.line_id, s.name
    FROM reach.station_node sn JOIN reach.station s ON s.id = sn.station_id
   WHERE sn.build_id = current_setting('reach.base_build_id')::bigint
), b AS (
  SELECT DISTINCT s.id, s.place_id, s.line_id, s.name
    FROM reach.station_node sn JOIN reach.station s ON s.id = sn.station_id
   WHERE sn.build_id = current_setting('reach.build_id')::bigint
), gone AS (
  SELECT * FROM a WHERE a.id NOT IN (SELECT id FROM b)
), came AS (
  SELECT * FROM b WHERE b.id NOT IN (SELECT id FROM a)
), renamed AS (
  SELECT g.id AS old_id, c.id AS new_id, g.name AS old_name, c.name AS new_name, c.line_id, c.place_id
    FROM gone g JOIN came c ON c.place_id = g.place_id AND c.line_id = g.line_id
), x AS (
  SELECT 'renamed' AS state, r.old_name AS old_name, r.new_name AS name, r.line_id, r.place_id FROM renamed r
  UNION ALL
  SELECT 'added', NULL, c.name, c.line_id, c.place_id FROM came c WHERE c.id NOT IN (SELECT new_id FROM renamed)
  UNION ALL
  SELECT 'removed', NULL, g.name, g.line_id, g.place_id FROM gone g WHERE g.id NOT IN (SELECT old_id FROM renamed)
)
SELECT x.state, x.old_name, x.name, l.operator || ' ' || l.name AS line, p.name AS place_name
  FROM x JOIN reach.line l ON l.id = x.line_id JOIN place p ON p.id = x.place_id;
