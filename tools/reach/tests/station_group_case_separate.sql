-- tools/reach/tests/station_group_case_separate.sql：近くの同じ名前の駅の場所を、確かめて別の駅（separate）と書けば、版を作れる
-- （PR #180 の再レビュー）。station_group_case_unlisted.sql と同じ K2線の T3 を足し、separate に書く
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
INSERT INTO svc_station_group_separate VALUES (1, 'テスト鉄道', 'K2線');
