-- tools/reach/tests/station_group_case_unlisted.sql：書いていない同じ名前の駅の場所が主から 1 km 以内にあると失敗する
-- （N02 の更新で、確かめていない同じ名前の駅の場所が近くに増えた場合。PR #180 のレビュー）
-- T3 と同じ名前の駅の場所を、もう1つ（約 360m 西。新しい路線 K2線の駅）足し、定義には A線・K線の T3 だけを書く
INSERT INTO reach.line (operator, name, service_type, speed_kmh) VALUES ('テスト鉄道', 'K2線', 'conventional', 40);
INSERT INTO place (name, spatial_type, geom, origin)
VALUES ('T3駅', 'POINT', ST_SetSRID(ST_MakePoint(139.016, 35.00), 4326)::geography, 'OPERATOR');
INSERT INTO reach.station (place_id, line_id, name, geom)
SELECT p.id, l.id, 'T3', p.geom FROM place p, reach.line l
 WHERE l.name = 'K2線' AND p.name = 'T3駅' AND NOT EXISTS (SELECT 1 FROM reach.station s WHERE s.place_id = p.id);
INSERT INTO reach.node (build_id, line_id, geom)
SELECT current_setting('reach.build_id')::bigint, s.line_id, s.geom FROM reach.station s JOIN reach.line l ON l.id = s.line_id
 WHERE l.name = 'K2線';
INSERT INTO reach.station_node (build_id, station_id, node_id)
SELECT n.build_id, s.id, n.id FROM reach.station s JOIN reach.line l ON l.id = s.line_id AND l.name = 'K2線'
  JOIN reach.node n ON n.line_id = s.line_id AND ST_Equals(n.geom::geometry, s.geom::geometry)
 WHERE n.build_id = current_setting('reach.build_id')::bigint;
INSERT INTO svc_station_group VALUES (1, 'T3');
INSERT INTO svc_station_group_place VALUES (1, 1, 'テスト鉄道', 'A線'), (1, 2, 'テスト鉄道', 'K線');
