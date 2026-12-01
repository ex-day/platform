-- tools/reach/tests/station_group_case.sql：build_station_group.sql（1つの駅にまとめる駅。#163）を確かめる場合
-- service_graph.sql のあとに流す。T3 と同じ名前の駅の場所をもう1つ（約 180m 東。K線 T3–T9 の駅）と、T4 と同じ名前の駅の場所を
-- 遠く（約 2.7km 東。K線の T4）に足す。まとめる駅は svc_station_group・svc_station_group_place に入れる（場合ごとのファイルで）
INSERT INTO reach.line (operator, name, service_type, speed_kmh) VALUES ('テスト鉄道', 'K線', 'conventional', 40);
INSERT INTO place (name, spatial_type, geom, origin) VALUES
  ('T3駅', 'POINT', ST_SetSRID(ST_MakePoint(139.022, 35.00), 4326)::geography, 'OPERATOR'),
  ('T9駅', 'POINT', ST_SetSRID(ST_MakePoint(139.022, 35.01), 4326)::geography, 'OPERATOR'),
  ('T4駅', 'POINT', ST_SetSRID(ST_MakePoint(139.06, 35.00), 4326)::geography, 'OPERATOR');
INSERT INTO place_kind (place_id, kind)
SELECT p.id, '駅' FROM place p WHERE p.name IN ('T3駅', 'T9駅', 'T4駅') AND NOT EXISTS (SELECT 1 FROM place_kind k WHERE k.place_id = p.id);
INSERT INTO reach.station (place_id, line_id, name, geom)
SELECT p.id, l.id, regexp_replace(p.name, '駅$', ''), p.geom
  FROM place p, reach.line l
 WHERE l.name = 'K線' AND NOT EXISTS (SELECT 1 FROM reach.station s WHERE s.place_id = p.id) AND p.name IN ('T3駅', 'T9駅', 'T4駅');
INSERT INTO reach.node (build_id, line_id, geom)
SELECT current_setting('reach.build_id')::bigint, s.line_id, s.geom FROM reach.station s JOIN reach.line l ON l.id = s.line_id
 WHERE l.name = 'K線';
INSERT INTO reach.station_node (build_id, station_id, node_id)
SELECT n.build_id, s.id, n.id FROM reach.station s JOIN reach.line l ON l.id = s.line_id AND l.name = 'K線'
  JOIN reach.node n ON n.line_id = s.line_id AND ST_Equals(n.geom::geometry, s.geom::geometry)
 WHERE n.build_id = current_setting('reach.build_id')::bigint;
CREATE TEMP TABLE svc_station_group (ord integer PRIMARY KEY, name text NOT NULL);
CREATE TEMP TABLE svc_station_group_place (ord integer NOT NULL, seq integer NOT NULL, operator text NOT NULL, line_name text NOT NULL,
                                           PRIMARY KEY (ord, seq));
CREATE TEMP TABLE svc_station_group_separate (ord integer NOT NULL, operator text NOT NULL, line_name text NOT NULL,
                                              PRIMARY KEY (ord, operator, line_name));
