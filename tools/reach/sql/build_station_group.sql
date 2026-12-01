-- ex-day：版の鉄道のグラフで、同じ名前で駅の場所が分かれている駅を1つの駅としてまとめる（F06「データの形」1、#163。DB V7）
--
-- reach_build.py が、build_rail.sql・build_service.sql のあとに、同じセッションで流す。定義（tools/reach/station_groups.toml）は
-- 一時の表 svc_station_group（ord・name）と svc_station_group_place（ord・seq・operator・line_name。seq 1 が主）、
-- svc_station_group_separate（ord・operator・line_name。確かめてまとめないと決めた、近くの同じ名前の駅の場所）に入れておく。
--
-- - まとまり：定義に書いた駅の場所だけ（人が確かめた駅の場所。PR #180 のレビュー）。駅の場所は、同じ名前（NFC にそろえる）で、
--   書いた N02 の路線の駅があり、版のグラフに点がある駅の場所で探す。主でない駅の場所を reach.build_station_group に入れる
-- - 乗換の辺：まとまりの中の違う駅の場所の、駅の点（N02 の路線の点と系統の点）どうし。分は乗換の分（reach.transfer_minutes）
-- - 失敗にするもの（確かめ直す）：路線で駅の場所が1つに決まらない、2つの路線が同じ駅の場所を指す、同じ駅の場所が2つの
--   まとまりに入る、主から 1 km より離れた駅の場所がある、places にも separate にも書いていない同じ名前の駅の場所が主から
--   1 km 以内にある、separate に書いた路線で駅の場所が1つに決まらない（places の駅の場所は数えない）
--   （N02 の更新で駅の場所が増えた・分かれたときに、確かめずにまとめたり、まとめ漏れたりしないように）

-- 定義の駅の場所の候補：同じ名前で、書いた路線の駅があり、版のグラフに点がある駅の場所
CREATE TEMP TABLE grp_candidate AS
SELECT gp.ord, gp.seq, g.name, gp.operator, gp.line_name, s.place_id
  FROM svc_station_group g
  JOIN svc_station_group_place gp ON gp.ord = g.ord
  LEFT JOIN reach.line l ON l.operator = gp.operator AND l.name = gp.line_name
  LEFT JOIN reach.station s ON s.line_id = l.id AND normalize(s.name, NFC) = normalize(g.name, NFC)
        AND EXISTS (SELECT 1 FROM reach.station_node sn
                     WHERE sn.station_id = s.id AND sn.build_id = current_setting('reach.build_id')::bigint);

DO $$
DECLARE r record;
BEGIN
  SELECT string_agg(name || '：' || operator || ' ' || line_name || '（' || n || '）', '、') AS bad INTO r
    FROM (SELECT name, operator, line_name, count(DISTINCT place_id) AS n FROM grp_candidate
           GROUP BY ord, seq, name, operator, line_name) x
   WHERE n <> 1;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、路線で駅の場所が1つに決まらない（括弧は見つかった駅の場所の数）：%', r.bad;
  END IF;
END $$;

CREATE TEMP TABLE grp_place AS
SELECT DISTINCT ord, seq, name, place_id FROM grp_candidate;

CREATE TEMP TABLE grp_main AS
SELECT ord, name, place_id AS main_place_id FROM grp_place WHERE seq = 1;

-- separate の駅の場所の候補（下で1つに決まることを確かめ、その駅の場所だけを「書いていない駅の場所」の確かめから外す）
CREATE TEMP TABLE grp_separate AS
SELECT DISTINCT x.ord, x.operator, x.line_name, s.place_id
  FROM svc_station_group_separate x
  JOIN svc_station_group g ON g.ord = x.ord
  JOIN reach.line l ON l.operator = x.operator AND l.name = x.line_name
  JOIN reach.station s ON s.line_id = l.id AND normalize(s.name, NFC) = normalize(g.name, NFC)
 WHERE EXISTS (SELECT 1 FROM reach.station_node sn
                WHERE sn.station_id = s.id AND sn.build_id = current_setting('reach.build_id')::bigint)
   AND NOT EXISTS (SELECT 1 FROM grp_place gp WHERE gp.ord = x.ord AND gp.place_id = s.place_id);

DO $$
DECLARE r record;
BEGIN
  SELECT string_agg(DISTINCT a.name, '、') AS bad INTO r
    FROM grp_place a JOIN grp_place b ON b.ord = a.ord AND b.seq > a.seq AND b.place_id = a.place_id;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、2つの路線が同じ駅の場所を指す：%', r.bad;
  END IF;
  SELECT string_agg(DISTINCT gp.name, '、') AS bad INTO r
    FROM grp_place gp JOIN grp_place other ON other.place_id = gp.place_id AND other.ord <> gp.ord;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、同じ駅の場所が2つのまとまりに入る：%', r.bad;
  END IF;
  SELECT string_agg(gp.name || '（' || round(ST_Distance(pm.geom, pp.geom)) || 'm）', '、' ORDER BY gp.ord) AS bad INTO r
    FROM grp_place gp JOIN grp_main gm ON gm.ord = gp.ord
    JOIN place pm ON pm.id = gm.main_place_id JOIN place pp ON pp.id = gp.place_id
   WHERE NOT ST_DWithin(pm.geom, pp.geom, 1000);
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、主の駅の場所から 1 km より離れた駅の場所がある：%', r.bad;
  END IF;
  -- separate（確かめてまとめないと決めた駅の場所）は、places と同じく駅の場所1つに決まること（同じ名前で、書いた路線の駅があり、
  -- 版のグラフに点があり、places の駅の場所でない）。0 なら N02 の更新でなくなった、2つ以上なら確かめていない駅の場所が増えた
  -- （PR #180 の再レビュー）
  SELECT string_agg(name || '：' || operator || ' ' || line_name || '（' || n || '）', '、') AS bad INTO r
    FROM (SELECT x.ord, g.name, x.operator, x.line_name, count(DISTINCT gs.place_id) AS n
            FROM svc_station_group_separate x JOIN svc_station_group g ON g.ord = x.ord
            LEFT JOIN grp_separate gs ON gs.ord = x.ord AND gs.operator = x.operator AND gs.line_name = x.line_name
           GROUP BY x.ord, g.name, x.operator, x.line_name) y
   WHERE n <> 1;
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅の separate で、書いた路線で駅の場所が1つに決まらない（括弧は見つかった駅の場所の数。places の駅の場所は数えない）：%', r.bad;
  END IF;
  -- places にも separate にも書いていない同じ名前の駅の場所（版のグラフに点がある駅）が、主から 1 km 以内にある
  SELECT string_agg(gm.name || '（' || round(ST_Distance(pm.geom, px.geom)) || 'm、'
                    || (SELECT string_agg(DISTINCT l.operator || ' ' || l.name, '・') FROM reach.station s2
                          JOIN reach.line l ON l.id = s2.line_id WHERE s2.place_id = px.id) || '）', '、') AS bad INTO r
    FROM grp_main gm JOIN place pm ON pm.id = gm.main_place_id
    JOIN place px ON ST_DWithin(pm.geom, px.geom, 1000)
   WHERE EXISTS (SELECT 1 FROM reach.station s
                   JOIN reach.station_node sn ON sn.station_id = s.id AND sn.build_id = current_setting('reach.build_id')::bigint
                  WHERE s.place_id = px.id AND normalize(s.name, NFC) = normalize(gm.name, NFC))
     AND NOT EXISTS (SELECT 1 FROM grp_place gp WHERE gp.ord = gm.ord AND gp.place_id = px.id)
     AND NOT EXISTS (SELECT 1 FROM grp_separate gs WHERE gs.ord = gm.ord AND gs.place_id = px.id);
  IF r.bad IS NOT NULL THEN
    RAISE EXCEPTION 'まとめる駅で、書いていない同じ名前の駅の場所が主から 1 km 以内にある（同じ駅の中で乗り換えられるか確かめ、places に足すか、別の駅なら separate に路線とまとめない理由を書く）：%', r.bad;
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
