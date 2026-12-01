-- tools/reach/tests/station_group_case_separate_ambiguous.sql：separate の1つの書き方に、駅の場所が2つ当たると失敗する
-- （N02 の更新で、同じ路線・同じ名前の駅の場所が近くにもう1つ増えた場合。PR #180 の再レビュー）
-- station_group_case_separate.sql の K2線の T3（約 360m 西）に加えて、K2線の T3 をもう1つ（約 270m 西）足す
INSERT INTO place (name, spatial_type, geom, origin)
VALUES ('T3駅', 'POINT', ST_SetSRID(ST_MakePoint(139.017, 35.00), 4326)::geography, 'OPERATOR');
INSERT INTO reach.station (place_id, line_id, name, geom)
SELECT p.id, l.id, 'T3', p.geom FROM place p, reach.line l
 WHERE l.name = 'K2線' AND p.name = 'T3駅' AND NOT EXISTS (SELECT 1 FROM reach.station s WHERE s.place_id = p.id);
INSERT INTO reach.node (build_id, line_id, geom)
SELECT current_setting('reach.build_id')::bigint, s.line_id, s.geom FROM reach.station s JOIN reach.line l ON l.id = s.line_id
 WHERE l.name = 'K2線' AND NOT EXISTS (SELECT 1 FROM reach.station_node sn WHERE sn.station_id = s.id);
INSERT INTO reach.station_node (build_id, station_id, node_id)
SELECT n.build_id, s.id, n.id FROM reach.station s JOIN reach.line l ON l.id = s.line_id AND l.name = 'K2線'
  JOIN reach.node n ON n.line_id = s.line_id AND ST_Equals(n.geom::geometry, s.geom::geometry)
 WHERE n.build_id = current_setting('reach.build_id')::bigint AND NOT EXISTS (SELECT 1 FROM reach.station_node x WHERE x.station_id = s.id);
