-- ex-day：版の鉄道のグラフで、同じ名前で駅の場所が分かれている駅を1つの駅としてまとめる（F06「データの形」1、#163。DB V7）
--
-- reach_build.py が、build_rail.sql・build_service.sql のあとに、同じセッションで流す。定義（tools/reach/station_groups.toml）は
-- 一時の表 svc_station_group（ord・name）に入れておく。
--
-- - まとまり：同じ名前（NFC にそろえる）で、版のグラフに点がある駅の場所。主は路線（N02 の駅）のいちばん多い駅の場所
--   （同じ数なら id の小さいほう）。主でない駅の場所を reach.build_station_group に入れる
-- - 乗換の辺：まとまりの中の違う駅の場所の、駅の点（N02 の路線の点と系統の点）どうし。分は乗換の分（reach.transfer_minutes）
-- - 失敗にするもの：同じ名前の駅の場所が1つしかない（2つ以上でなければまとめられない）、主から 1 km より離れた駅の場所がある

CREATE TEMP TABLE grp_place AS
SELECT g.ord, g.name, s.place_id, count(DISTINCT s.id) AS n_station
  FROM svc_station_group g
  JOIN reach.station s ON normalize(s.name, NFC) = normalize(g.name, NFC)
 WHERE EXISTS (SELECT 1 FROM reach.station_node sn
                WHERE sn.station_id = s.id AND sn.build_id = current_setting('reach.build_id')::bigint)
 GROUP BY g.ord, g.name, s.place_id;

CREATE TEMP TABLE grp_main AS
SELECT DISTINCT ON (ord) ord, name, place_id AS main_place_id
  FROM grp_place
 ORDER BY ord, n_station DESC, place_id;

DO $$
DECLARE r record;
BEGIN
  SELECT string_agg(g.name || '（' || coalesce(x.n, 0) || '）', '、' ORDER BY g.ord) AS bad INTO r
    FROM svc_station_group g
    LEFT JOIN (SELECT ord, count(*) AS n FROM grp_place GROUP BY ord) x ON x.ord = g.ord
   WHERE coalesce(x.n, 0) < 2;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、同じ名前の駅の場所が2つ以上ない（括弧は版のグラフにある駅の場所の数）：%', r.bad;
  END IF;
  SELECT string_agg(gp.name || '（' || round(ST_Distance(pm.geom, pp.geom)) || 'm）', '、' ORDER BY gp.ord) AS bad INTO r
    FROM grp_place gp JOIN grp_main gm ON gm.ord = gp.ord
    JOIN place pm ON pm.id = gm.main_place_id JOIN place pp ON pp.id = gp.place_id
   WHERE NOT ST_DWithin(pm.geom, pp.geom, 1000);
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、主の駅の場所から 1 km より離れた駅の場所がある：%', r.bad;
  END IF;
  SELECT string_agg(DISTINCT gp.name, '、') AS bad INTO r
    FROM grp_place gp JOIN grp_place other ON other.place_id = gp.place_id AND other.ord <> gp.ord;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、同じ駅の場所が2つのまとまりに入る：%', r.bad;
  END IF;
END $$;

INSERT INTO reach.build_station_group (build_id, place_id, main_place_id)
SELECT current_setting('reach.build_id')::bigint, gp.place_id, gm.main_place_id
  FROM grp_place gp JOIN grp_main gm ON gm.ord = gp.ord
 WHERE gp.place_id <> gm.main_place_id;

-- 乗換の辺：まとまりの中の違う駅の場所の、駅の点どうし（同じ駅の場所の中の乗換は build_rail.sql・build_service.sql で作った）
CREATE TEMP TABLE grp_node AS
SELECT gp.ord, gp.place_id, sn.node_id
  FROM grp_place gp
  JOIN reach.station s ON s.place_id = gp.place_id
  JOIN reach.station_node sn ON sn.station_id = s.id AND sn.build_id = current_setting('reach.build_id')::bigint;

INSERT INTO reach.edge (build_id, kind, source, target, cost, reverse_cost)
SELECT DISTINCT ON (a.node_id, b.node_id)
       current_setting('reach.build_id')::bigint, 'TRANSFER', a.node_id, b.node_id,
       current_setting('reach.transfer_minutes')::double precision, current_setting('reach.transfer_minutes')::double precision
  FROM grp_node a JOIN grp_node b ON b.ord = a.ord AND a.place_id < b.place_id;

-- ログに出す一覧（reach_build.py）：まとまりごとの駅の場所の数、主からいちばん遠い駅の場所の距離、足した乗換の辺の数
CREATE TEMP TABLE station_group_report AS
SELECT gm.ord, gm.name, count(DISTINCT gp.place_id) AS n_place,
       round(max(ST_Distance(pm.geom, pp.geom))) AS max_m,
       (SELECT count(*) FROM grp_node a JOIN grp_node b ON b.ord = a.ord AND a.place_id < b.place_id WHERE a.ord = gm.ord) AS n_edge
  FROM grp_main gm JOIN grp_place gp ON gp.ord = gm.ord
  JOIN place pm ON pm.id = gm.main_place_id JOIN place pp ON pp.id = gp.place_id
 GROUP BY gm.ord, gm.name;

ANALYZE reach.edge;
